package com.kianhamidi.housekeepr.wear.data

import com.google.android.gms.wearable.DataEvent
import com.google.android.gms.wearable.DataEventBuffer
import com.google.android.gms.wearable.DataMapItem
import com.google.android.gms.wearable.MessageEvent
import com.google.android.gms.wearable.WearableListenerService
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.launch

/**
 * Background WearableListenerService receiving phone-pushed snapshots under `/housekeepr/`.
 */
class WearWatchListenerService : WearableListenerService() {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    override fun onDataChanged(dataEvents: DataEventBuffer) {
        val updates = mutableListOf<Pair<String, String>>()
        try {
            for (event in dataEvents) {
                if (event.type != DataEvent.TYPE_CHANGED) continue
                val path = event.dataItem.uri.path ?: continue
                if (!path.startsWith("/housekeepr/")) continue
                val json = DataMapItem.fromDataItem(event.dataItem).dataMap.getString("json") ?: continue
                updates.add(path to json)
            }
        } finally {
            dataEvents.release()
        }

        if (updates.isEmpty()) return
        val repo = WearRepository.getInstance(applicationContext)
        scope.launch {
            updates.forEach { (path, json) ->
                repo.applyIncomingSnapshot(path, json)
            }
        }
    }

    override fun onMessageReceived(messageEvent: MessageEvent) {
        val path = messageEvent.path
        if (!path.startsWith("/housekeepr/")) return
        val payload = messageEvent.data.decodeToString()
        if (payload.isBlank()) return
        val repo = WearRepository.getInstance(applicationContext)
        scope.launch {
            repo.applyIncomingSnapshot(path, payload)
        }
    }
}
