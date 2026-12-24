package com.kianhamidi.housekeepr

import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.WearableListenerService
import org.json.JSONObject

/**
 * Receives watch-originated mutations (`/housekeepr/mutations/...`) and sync RPCs
 * (`/housekeepr/rpc/sync_now`) via Play Services Wearable Data Layer.
 */
class WearPhoneListenerService : WearableListenerService() {

    override fun onDataChanged(dataEvents: DataEventBuffer) {
        runCatching {
            for (event in dataEvents) {
                if (event.type != DataEvent.TYPE_CHANGED) continue
                val path = event.dataItem.uri.path ?: continue
                if (!path.startsWith(WearDataLayerBridge.PATH_MUTATIONS_PREFIX)) continue

                val dataMap = DataMapItem.fromDataItem(event.dataItem).dataMap
                val jsonPayload = dataMap.getString(WearDataLayerBridge.KEY_JSON) ?: continue
                handleIncomingPath(path, jsonPayload)
            }
        }
    }

    override fun onMessageReceived(messageEvent: MessageEvent) {
        runCatching {
            val path = messageEvent.path
            if (!path.startsWith(WearDataLayerBridge.PATH_MUTATIONS_PREFIX) &&
                path != WearDataLayerBridge.PATH_RPC_SYNC_NOW
            ) {
                return
            }
            val jsonPayload = if (messageEvent.data.isNotEmpty()) {
                String(messageEvent.data, Charsets.UTF_8)
            } else {
                "{}"
            }
            handleIncomingPath(path, jsonPayload)
        }
    }

    private fun handleIncomingPath(path: String, jsonPayload: String) {
        // Fast-path OpenGym live workout actions directly into OpenGymLiveWorkoutBridge
        // so active rest/set controls work even if only the OpenGym bridge is listening.
        if (path.startsWith("/housekeepr/mutations/opengym")) {
            runCatching {
                val obj = JSONObject(jsonPayload)
                val liveAction = obj.optString("liveAction", obj.optString("action", ""))
                if (liveAction in setOf("skip_rest", "add_rest", "toggle_pause", "complete_next_set", "finish_workout")) {
                    val delta = if (obj.has("deltaSeconds") && !obj.isNull("deltaSeconds")) {
                        obj.optInt("deltaSeconds")
                    } else {
                        null
                    }
                    OpenGymLiveWorkoutBridge.emitAction(applicationContext, liveAction, delta)
                }
            }
        }
        WearDataLayerBridge.emitWatchEvent(applicationContext, path, jsonPayload)
    }
}
