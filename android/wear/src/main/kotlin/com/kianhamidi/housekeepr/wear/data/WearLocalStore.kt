package com.kianhamidi.housekeepr.wear.data

import android.content.Context
import androidx.datastore.core.DataStore
import androidx.datastore.preferences.core.Preferences
import androidx.datastore.preferences.core.edit
import androidx.datastore.preferences.core.stringPreferencesKey
import androidx.datastore.preferences.preferencesDataStore
import kotlinx.coroutines.flow.first
import org.json.JSONArray
import org.json.JSONObject

private val Context.wearDataStore: DataStore<Preferences> by preferencesDataStore(
    name = "housekeepr_wear_store_v1",
)

/**
 * Offline-first DataStore Preferences persistence for all 4 feature snapshots
 * and the durable watch-to-phone mutation outbox.
 */
class WearLocalStore(private val context: Context) {

    private object Keys {
        val META = stringPreferencesKey("wear_meta_json")
        val SHOPPING = stringPreferencesKey("wear_shopping_json")
        val OPENGYM = stringPreferencesKey("wear_opengym_json")
        val COFFEE = stringPreferencesKey("wear_coffee_json")
        val FOOD = stringPreferencesKey("wear_food_json")
        val OUTBOX = stringPreferencesKey("wear_outbox_json")
    }

    suspend fun loadMeta(): WearSyncMeta = readJson(Keys.META) { WearSyncMeta.fromJson(it) } ?: WearSyncMeta()
    suspend fun saveMeta(meta: WearSyncMeta) = writeJson(Keys.META, meta.toJson().toString())

    suspend fun loadShopping(): WearShoppingState =
        readJson(Keys.SHOPPING) { WearShoppingState.fromJson(it) } ?: WearShoppingState()

    suspend fun saveShopping(state: WearShoppingState) =
        writeJson(Keys.SHOPPING, state.toJson().toString())

    suspend fun loadOpenGym(): WearOpenGymState =
        readJson(Keys.OPENGYM) { WearOpenGymState.fromJson(it) } ?: WearOpenGymState()

    suspend fun saveOpenGym(state: WearOpenGymState) =
        writeJson(Keys.OPENGYM, state.toJson().toString())

    suspend fun loadCoffee(): WearCoffeeState =
        readJson(Keys.COFFEE) { WearCoffeeState.fromJson(it) } ?: WearCoffeeState()

    suspend fun saveCoffee(state: WearCoffeeState) =
        writeJson(Keys.COFFEE, state.toJson().toString())

    suspend fun loadFood(): WearFoodState =
        readJson(Keys.FOOD) { WearFoodState.fromJson(it) } ?: WearFoodState()

    suspend fun saveFood(state: WearFoodState) =
        writeJson(Keys.FOOD, state.toJson().toString())

    suspend fun loadOutbox(): List<WearPendingMutation> {
        val raw = runCatching { context.wearDataStore.data.first()[Keys.OUTBOX] }.getOrNull() ?: return emptyList()
        return runCatching {
            val arr = JSONArray(raw)
            buildList(arr.length()) {
                for (i in 0 until arr.length()) {
                    arr.optJSONObject(i)?.let { add(WearPendingMutation.fromJson(it)) }
                }
            }
        }.getOrDefault(emptyList())
    }

    suspend fun saveOutbox(items: List<WearPendingMutation>) {
        val arr = JSONArray().apply { items.forEach { put(it.toJson()) } }
        writeJson(Keys.OUTBOX, arr.toString())
    }

    private suspend fun <T> readJson(key: Preferences.Key<String>, parser: (JSONObject) -> T): T? {
        val raw = runCatching { context.wearDataStore.data.first()[key] }.getOrNull() ?: return null
        return runCatching { parser(JSONObject(raw)) }.getOrNull()
    }

    private suspend fun writeJson(key: Preferences.Key<String>, json: String) {
        runCatching {
            context.wearDataStore.edit { prefs ->
                prefs[key] = json
            }
        }
    }
}
