package com.kianhamidi.housekeepr.wear.data

import android.content.Context
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.PutDataMapRequest
import com.google.android.gms.wearable.Wearable
import kotlinx.coroutines.tasks.await

object WearDataPaths {
    const val META = "/housekeepr/meta"
    const val SHOPPING = "/housekeepr/shopping"
    const val OPENGYM_TEMPLATES = "/housekeepr/opengym/templates"
    const val OPENGYM_ACTIVE = "/housekeepr/opengym/active"
    const val COFFEE = "/housekeepr/coffee"
    const val FOOD = "/housekeepr/food"

    const val MUTATION_SHOPPING_PREFIX = "/housekeepr/mutations/shopping/"
    const val MUTATION_OPENGYM_PREFIX = "/housekeepr/mutations/opengym/"
    const val MUTATION_FOOD_PREFIX = "/housekeepr/mutations/food/"
    const val RPC_SYNC_NOW = "/housekeepr/rpc/sync_now"
}

/**
 * Play Services Wearable Data Layer client for the watch.
 * All calls fail silently if Play Services Wearable is unavailable or no phone is connected.
 */
class WearDataLayerClient(private val context: Context) {

    suspend fun isPhoneConnected(): Boolean = runCatching {
        Wearable.getNodeClient(context).connectedNodes.await().isNotEmpty()
    }.getOrDefault(false)

    suspend fun readAllCachedSnapshots(): Map<String, String> = runCatching {
        val items = Wearable.getDataClient(context).dataItems.await()
        try {
            buildMap {
                for (item in items) {
                    val path = item.uri.path ?: continue
                    if (!path.startsWith("/housekeepr/")) continue
                    val json = DataMapItem.fromDataItem(item).dataMap.getString("json") ?: continue
                    put(path, json)
                }
            }
        } finally {
            items.release()
        }
    }.getOrDefault(emptyMap())

    suspend fun sendMutation(mutation: WearPendingMutation): Boolean = runCatching {
        val request = PutDataMapRequest.create(mutation.path).apply {
            dataMap.putString("id", mutation.id)
            dataMap.putString("module", mutation.module)
            dataMap.putString("json", mutation.payloadJson)
            dataMap.putLong("createdAtMs", mutation.createdAtMs)
        }.asPutDataRequest().setUrgent()
        Wearable.getDataClient(context).putDataItem(request).await()
        true
    }.getOrDefault(false)

    suspend fun requestPhoneSync(): Boolean = runCatching {
        val nodes = Wearable.getNodeClient(context).connectedNodes.await()
        if (nodes.isEmpty()) return false
        val msgClient = Wearable.getMessageClient(context)
        nodes.forEach { node ->
            runCatching {
                msgClient.sendMessage(node.id, WearDataPaths.RPC_SYNC_NOW, ByteArray(0)).await()
            }
        }
        true
    }.getOrDefault(false)
}
