package com.kianhamidi.housekeepr

import android.content.Context
import android.os.Handler
import android.os.Looper
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodCall
import io.flutter.plugin.common.MethodChannel
import org.json.JSONArray
import org.json.JSONObject

/**
 * Headless, fail-silent bridge between Flutter and Play Services Wearable Data Layer.
 *
 * Mirrors [OpenGymLiveWorkoutBridge]: streams incoming watch mutations directly to Dart
 * when the Flutter engine is attached, or queues them in SharedPreferences when backgrounded.
 */
object WearDataLayerBridge {
    const val METHOD_CHANNEL = "housekeepr/wear_sync"
    const val EVENT_CHANNEL = "housekeepr/wear_sync_events"

    const val PATH_META = "/housekeepr/meta"
    const val PATH_SHOPPING = "/housekeepr/shopping"
    const val PATH_OPENGYM_TEMPLATES = "/housekeepr/opengym/templates"
    const val PATH_OPENGYM_ACTIVE = "/housekeepr/opengym/active"
    const val PATH_COFFEE = "/housekeepr/coffee"
    const val PATH_FOOD = "/housekeepr/food"
    const val PATH_MUTATIONS_PREFIX = "/housekeepr/mutations/"
    const val PATH_RPC_SYNC_NOW = "/housekeepr/rpc/sync_now"

    const val KEY_JSON = "json"
    const val KEY_UPDATED_AT_MS = "updatedAtMs"

    private const val PREFS_NAME = "wear_pending_mutations_v1"
    private const val KEY_QUEUE = "queue"
    private const val MAX_QUEUED_MUTATIONS = 200

    @Volatile
    private var eventSink: EventChannel.EventSink? = null
    private val mainHandler = Handler(Looper.getMainLooper())
    private val queueLock = Any()

    fun setEventSink(sink: EventChannel.EventSink?) {
        eventSink = sink
    }

    fun onMethodCall(context: Context, call: MethodCall, result: MethodChannel.Result) {
        when (call.method) {
            "pushSnapshot" -> {
                val path = call.argument<String>("path")
                val jsonPayload = call.argument<String>("json")
                if (path.isNullOrBlank() || jsonPayload == null) {
                    result.success(false)
                    return
                }
                pushSnapshot(context.applicationContext, path, jsonPayload) { ok ->
                    result.success(ok)
                }
            }
            "consumePendingMutations" -> {
                result.success(consumePendingMutations(context.applicationContext))
            }
            "isWearConnected" -> {
                checkWearConnected(context.applicationContext) { connected ->
                    result.success(connected)
                }
            }
            else -> result.notImplemented()
        }
    }

    /**
     * Pushes a compact JSON snapshot to Play Services [DataClient] at [path].
     * Strictly fail-silent: never throws if Play Services or a paired watch is unavailable.
     */
    fun pushSnapshot(
        context: Context,
        path: String,
        jsonPayload: String,
        onComplete: ((Boolean) -> Unit)? = null,
    ) {
        runCatching {
            val request = PutDataMapRequest.create(path).apply {
                dataMap.putString(KEY_JSON, jsonPayload)
                dataMap.putLong(KEY_UPDATED_AT_MS, System.currentTimeMillis())
            }.asPutDataRequest().setUrgent()

            Wearable.getDataClient(context.applicationContext)
                .putDataItem(request)
                .addOnSuccessListener { onComplete?.invoke(true) }
                .addOnFailureListener { onComplete?.invoke(false) }
        }.onFailure {
            onComplete?.invoke(false)
        }
    }

    /**
     * Mirrors the active OpenGym live workout state directly to `/housekeepr/opengym/active`.
     */
    fun pushOpenGymActiveState(context: Context, state: OpenGymLiveWorkoutState?) {
        runCatching {
            val json = if (state == null) {
                JSONObject().apply {
                    put("active", false)
                    put("updatedAtMs", System.currentTimeMillis())
                }.toString()
            } else {
                val nextSets = JSONArray()
                for (next in state.nextSetsQueue) {
                    nextSets.put(
                        JSONObject().apply {
                            put("exerciseName", next.exerciseName)
                            put("setSummary", next.setSummary)
                            put("restSeconds", next.restSeconds)
                        }
                    )
                }
                JSONObject().apply {
                    put("active", true)
                    put("workoutName", state.workoutTitle)
                    put("workoutTitle", state.workoutTitle)
                    put("exerciseName", state.exerciseName)
                    put("setSummary", state.setSummary)
                    put("completedSets", state.completedSets)
                    put("completedSetsCount", state.completedSets)
                    put("totalSets", state.totalSets)
                    put("totalSetsCount", state.totalSets)
                    put("startedAtMs", state.workoutStartedAtMs)
                    put("workoutStartedAtMs", state.workoutStartedAtMs)
                    put("elapsedSecondsAtUpdate", state.elapsedSecondsAtUpdate)
                    put("isPaused", state.isPaused)
                    put("pausedAtMs", state.pausedAtMs)
                    put("restEndsAtMs", state.restEndsAtMs)
                    put("restTotalSeconds", state.restTotalSeconds)
                    put("hasNextIncompleteSet", state.hasNextIncompleteSet)
                    put("nextSetsQueue", nextSets)
                    put("updatedAtMs", System.currentTimeMillis())
                }.toString()
            }
            pushSnapshot(context.applicationContext, PATH_OPENGYM_ACTIVE, json)
        }
    }

    /**
     * Delivers an incoming watch mutation or RPC to Dart immediately if foregrounded,
     * or persists it in SharedPreferences for drain on next app launch/resume.
     */
    fun emitWatchEvent(context: Context, path: String, jsonPayload: String) {
        val appContext = context.applicationContext
        val payload = mapOf(
            "path" to path,
            "json" to jsonPayload,
            "receivedAtMs" to System.currentTimeMillis(),
        )

        val sink = eventSink
        if (sink != null) {
            mainHandler.post {
                val activeSink = eventSink
                if (activeSink != null) {
                    runCatching { activeSink.success(payload) }
                        .onFailure { enqueuePendingMutation(appContext, payload) }
                } else {
                    enqueuePendingMutation(appContext, payload)
                }
            }
        } else {
            enqueuePendingMutation(appContext, payload)
        }
    }

    private fun enqueuePendingMutation(context: Context, payload: Map<String, Any>) {
        synchronized(queueLock) {
            runCatching {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val existingRaw = prefs.getString(KEY_QUEUE, null)
                val arr = if (!existingRaw.isNullOrBlank()) {
                    runCatching { JSONArray(existingRaw) }.getOrElse { JSONArray() }
                } else {
                    JSONArray()
                }
                arr.put(
                    JSONObject().apply {
                        put("path", payload["path"] as? String ?: "")
                        put("json", payload["json"] as? String ?: "{}")
                        put("receivedAtMs", (payload["receivedAtMs"] as? Number)?.toLong() ?: System.currentTimeMillis())
                    }
                )
                val trimmed = if (arr.length() > MAX_QUEUED_MUTATIONS) {
                    JSONArray().apply {
                        val start = arr.length() - MAX_QUEUED_MUTATIONS
                        for (i in start until arr.length()) {
                            put(arr.get(i))
                        }
                    }
                } else {
                    arr
                }
                prefs.edit().putString(KEY_QUEUE, trimmed.toString()).apply()
            }
        }
    }

    fun consumePendingMutations(context: Context): List<Map<String, Any>> {
        synchronized(queueLock) {
            return runCatching {
                val prefs = context.getSharedPreferences(PREFS_NAME, Context.MODE_PRIVATE)
                val raw = prefs.getString(KEY_QUEUE, null) ?: return emptyList()
                prefs.edit().remove(KEY_QUEUE).apply()
                val arr = JSONArray(raw)
                val out = ArrayList<Map<String, Any>>(arr.length())
                for (i in 0 until arr.length()) {
                    val obj = arr.optJSONObject(i) ?: continue
                    out.add(
                        mapOf(
                            "path" to obj.optString("path", ""),
                            "json" to obj.optString("json", "{}"),
                            "receivedAtMs" to obj.optLong("receivedAtMs", 0L),
                        )
                    )
                }
                out
            }.getOrElse { emptyList() }
        }
    }

    private fun checkWearConnected(context: Context, onResult: (Boolean) -> Unit) {
        runCatching {
            Wearable.getNodeClient(context.applicationContext)
                .connectedNodes
                .addOnSuccessListener { nodes -> onResult(nodes.isNotEmpty()) }
                .addOnFailureListener { onResult(false) }
        }.onFailure {
            onResult(false)
        }
    }
}
