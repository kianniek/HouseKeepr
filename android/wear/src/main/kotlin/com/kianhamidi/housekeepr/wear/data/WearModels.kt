package com.kianhamidi.housekeepr.wear.data

import org.json.JSONArray
import org.json.JSONObject

// ---------------------------------------------------------------------------
// JSON Helpers (guard against org.json returning literal "null" for JSON null)
// ---------------------------------------------------------------------------

private fun JSONObject.optNullableString(key: String): String? {
    if (!has(key) || isNull(key)) return null
    val value = optString(key, "").trim()
    return if (value.isEmpty() || value == "null") null else value
}

// ---------------------------------------------------------------------------
// Sync Metadata & Outbox
// ---------------------------------------------------------------------------

data class WearSyncMeta(
    val householdReady: Boolean = false,
    val isPhoneConnected: Boolean = false,
    val lastSyncedAtMs: Long = 0L,
    val pendingMutationsCount: Int = 0,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("householdReady", householdReady)
        put("isPhoneConnected", isPhoneConnected)
        put("lastSyncedAtMs", lastSyncedAtMs)
        put("pendingMutationsCount", pendingMutationsCount)
    }

    companion object {
        fun fromJson(json: JSONObject): WearSyncMeta = WearSyncMeta(
            householdReady = json.optBoolean("householdReady", false),
            isPhoneConnected = json.optBoolean("isPhoneConnected", false),
            lastSyncedAtMs = json.optLong("lastSyncedAtMs", json.optLong("updatedAtMs", 0L)),
            pendingMutationsCount = json.optInt("pendingMutationsCount", 0),
        )
    }
}

data class WearPendingMutation(
    val id: String,
    val module: String, // "shopping" | "opengym" | "food"
    val path: String,
    val payloadJson: String,
    val createdAtMs: Long,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id)
        put("module", module)
        put("path", path)
        put("payloadJson", payloadJson)
        put("createdAtMs", createdAtMs)
    }

    companion object {
        fun fromJson(json: JSONObject): WearPendingMutation = WearPendingMutation(
            id = json.optString("id"),
            module = json.optString("module"),
            path = json.optString("path"),
            payloadJson = json.optString("payloadJson"),
            createdAtMs = json.optLong("createdAtMs", 0L),
        )
    }
}

// ---------------------------------------------------------------------------
// 1. Shopping List
// ---------------------------------------------------------------------------

data class WearGroceryItem(
    val id: String,
    val name: String,
    val quantity: Double = 1.0,
    val unit: String = "",
    val category: String = "other",
    val checked: Boolean = false,
    val isRecipe: Boolean = false,
    val parentRecipeId: String? = null,
    val updatedAtMs: Long = 0L,
    val serverVersion: Int = 0,
) {
    fun quantityLabel(): String {
        val qtyStr = if (quantity % 1.0 == 0.0) quantity.toInt().toString() else "%.1f".format(quantity)
        return if (unit.isNotBlank()) "$qtyStr $unit" else qtyStr
    }

    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id)
        put("name", name)
        put("quantity", quantity)
        put("unit", unit)
        put("category", category)
        put("checked", checked)
        put("isRecipe", isRecipe)
        if (parentRecipeId != null) put("parentRecipeId", parentRecipeId)
        put("updatedAtMs", updatedAtMs)
        put("serverVersion", serverVersion)
    }

    companion object {
        fun fromJson(json: JSONObject): WearGroceryItem = WearGroceryItem(
            id = json.optString("id"),
            name = json.optString("name"),
            quantity = json.optDouble("quantity", 1.0),
            unit = json.optNullableString("unit") ?: "",
            category = json.optString("category", "other"),
            checked = json.optBoolean("checked", false),
            isRecipe = json.optBoolean("isRecipe", false),
            parentRecipeId = json.optNullableString("parentRecipeId"),
            updatedAtMs = json.optLong("updatedAtMs", 0L),
            serverVersion = json.optInt("serverVersion", 0),
        )
    }
}

data class WearShoppingState(
    val items: List<WearGroceryItem> = emptyList(),
    val updatedAtMs: Long = 0L,
) {
    val uncheckedItems: List<WearGroceryItem>
        get() = items.filter { !it.checked && !it.isRecipe }

    val checkedItems: List<WearGroceryItem>
        get() = items.filter { it.checked && !it.isRecipe }

    val uncheckedCount: Int
        get() = uncheckedItems.size

    fun toJson(): JSONObject = JSONObject().apply {
        put("updatedAtMs", updatedAtMs)
        put("items", JSONArray().apply { items.forEach { put(it.toJson()) } })
    }

    companion object {
        fun fromJson(json: JSONObject): WearShoppingState {
            val arr = json.optJSONArray("items") ?: JSONArray()
            val list = buildList(arr.length()) {
                for (i in 0 until arr.length()) {
                    arr.optJSONObject(i)?.let { add(WearGroceryItem.fromJson(it)) }
                }
            }
            return WearShoppingState(
                items = list,
                updatedAtMs = json.optLong("updatedAtMs", 0L),
            )
        }
    }
}

// ---------------------------------------------------------------------------
// 2. OpenGym
// ---------------------------------------------------------------------------

data class WearWorkoutTemplate(
    val id: String,
    val name: String,
    val isFavorite: Boolean = false,
    val exerciseCount: Int = 0,
    val estimatedMinutes: Int = 45,
    val primaryExerciseName: String = "",
    val defaultRestSeconds: Int = 90,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id)
        put("name", name)
        put("isFavorite", isFavorite)
        put("exerciseCount", exerciseCount)
        put("estimatedMinutes", estimatedMinutes)
        put("primaryExerciseName", primaryExerciseName)
        put("defaultRestSeconds", defaultRestSeconds)
    }

    companion object {
        fun fromJson(json: JSONObject): WearWorkoutTemplate = WearWorkoutTemplate(
            id = json.optString("id"),
            name = json.optString("name"),
            isFavorite = json.optBoolean("isFavorite", false),
            exerciseCount = json.optInt("exerciseCount", 0),
            estimatedMinutes = json.optInt("estimatedMinutes", 45),
            primaryExerciseName = json.optString("primaryExerciseName", ""),
            defaultRestSeconds = json.optInt("defaultRestSeconds", 90),
        )
    }
}

data class WearWorkoutSet(
    val exerciseId: String,
    val exerciseName: String,
    val setNumber: Int,
    val totalSetsForExercise: Int,
    val weightKg: Double = 0.0,
    val reps: Int = 10,
    val restSeconds: Int = 90,
    val isCompleted: Boolean = false,
    val isPr: Boolean = false,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("exerciseId", exerciseId)
        put("exerciseName", exerciseName)
        put("setNumber", setNumber)
        put("totalSetsForExercise", totalSetsForExercise)
        put("weightKg", weightKg)
        put("reps", reps)
        put("restSeconds", restSeconds)
        put("isCompleted", isCompleted)
        put("isPr", isPr)
    }

    companion object {
        fun fromJson(json: JSONObject): WearWorkoutSet = WearWorkoutSet(
            exerciseId = json.optString("exerciseId"),
            exerciseName = json.optString("exerciseName"),
            setNumber = json.optInt("setNumber", 1),
            totalSetsForExercise = json.optInt("totalSetsForExercise", 3),
            weightKg = json.optDouble("weightKg", json.optDouble("weight", 0.0)),
            reps = json.optInt("reps", 10),
            restSeconds = json.optInt("restSeconds", 90),
            isCompleted = json.optBoolean("isCompleted", false),
            isPr = json.optBoolean("isPr", false),
        )
    }
}

data class WearActiveWorkout(
    val workoutId: String,
    val workoutName: String,
    val startedAtMs: Long,
    val isPaused: Boolean = false,
    val accumulatedPausedMs: Long = 0L,
    val pausedAtMs: Long? = null,
    val restEndsAtMs: Long? = null,
    val restTotalSeconds: Int = 90,
    val currentSetIndex: Int = 0,
    val completedSetsCount: Int = 0,
    val totalSetsCount: Int = 0,
    val totalVolumeKg: Double = 0.0,
    val sets: List<WearWorkoutSet> = emptyList(),
) {
    val currentSet: WearWorkoutSet?
        get() = sets.getOrNull(currentSetIndex) ?: sets.firstOrNull { !it.isCompleted }

    val nextSet: WearWorkoutSet?
        get() = sets.getOrNull(currentSetIndex + 1)

    fun isResting(nowMs: Long = System.currentTimeMillis()): Boolean =
        restEndsAtMs != null && restEndsAtMs > nowMs

    fun remainingRestSeconds(nowMs: Long = System.currentTimeMillis()): Int {
        val ends = restEndsAtMs ?: return 0
        return ((ends - nowMs).coerceAtLeast(0L) / 1000L).toInt()
    }

    fun elapsedSeconds(nowMs: Long = System.currentTimeMillis()): Long {
        val effectiveEnd = if (isPaused && pausedAtMs != null) pausedAtMs else nowMs
        return ((effectiveEnd - startedAtMs - accumulatedPausedMs).coerceAtLeast(0L)) / 1000L
    }

    fun toJson(): JSONObject = JSONObject().apply {
        put("workoutId", workoutId)
        put("workoutName", workoutName)
        put("startedAtMs", startedAtMs)
        put("isPaused", isPaused)
        put("accumulatedPausedMs", accumulatedPausedMs)
        if (pausedAtMs != null) put("pausedAtMs", pausedAtMs)
        if (restEndsAtMs != null) put("restEndsAtMs", restEndsAtMs)
        put("restTotalSeconds", restTotalSeconds)
        put("currentSetIndex", currentSetIndex)
        put("completedSetsCount", completedSetsCount)
        put("totalSetsCount", totalSetsCount)
        put("totalVolumeKg", totalVolumeKg)
        put("sets", JSONArray().apply { sets.forEach { put(it.toJson()) } })
    }

    companion object {
        fun fromJson(json: JSONObject): WearActiveWorkout {
            val arr = json.optJSONArray("sets") ?: json.optJSONArray("nextSetsQueue") ?: JSONArray()
            val setList = buildList(arr.length()) {
                for (i in 0 until arr.length()) {
                    arr.optJSONObject(i)?.let { add(WearWorkoutSet.fromJson(it)) }
                }
            }
            val restEnds = if (json.has("restEndsAtMs") && !json.isNull("restEndsAtMs")) {
                json.optLong("restEndsAtMs").takeIf { it > 0L }
            } else {
                null
            }
            val pausedAt = if (json.has("pausedAtMs") && !json.isNull("pausedAtMs")) {
                json.optLong("pausedAtMs").takeIf { it > 0L }
            } else {
                null
            }
            return WearActiveWorkout(
                workoutId = json.optString("workoutId", json.optString("id", "active")),
                workoutName = json.optString("workoutName", json.optString("title", "Workout")),
                startedAtMs = json.optLong("startedAtMs", System.currentTimeMillis()),
                isPaused = json.optBoolean("isPaused", false),
                accumulatedPausedMs = json.optLong("accumulatedPausedMs", 0L),
                pausedAtMs = pausedAt,
                restEndsAtMs = restEnds,
                restTotalSeconds = json.optInt("restTotalSeconds", 90),
                currentSetIndex = json.optInt("currentSetIndex", 0),
                completedSetsCount = json.optInt("completedSetsCount", setList.count { it.isCompleted }),
                totalSetsCount = json.optInt("totalSetsCount", setList.size),
                totalVolumeKg = json.optDouble("totalVolumeKg", 0.0),
                sets = setList,
            )
        }
    }
}

data class WearOpenGymState(
    val templates: List<WearWorkoutTemplate> = emptyList(),
    val activeWorkout: WearActiveWorkout? = null,
    val updatedAtMs: Long = 0L,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("updatedAtMs", updatedAtMs)
        put("templates", JSONArray().apply { templates.forEach { put(it.toJson()) } })
        if (activeWorkout != null) put("activeWorkout", activeWorkout.toJson())
    }

    companion object {
        fun fromJson(json: JSONObject): WearOpenGymState {
            val arr = json.optJSONArray("templates") ?: JSONArray()
            val templates = buildList(arr.length()) {
                for (i in 0 until arr.length()) {
                    arr.optJSONObject(i)?.let { add(WearWorkoutTemplate.fromJson(it)) }
                }
            }
            val activeObj = json.optJSONObject("activeWorkout")
            return WearOpenGymState(
                templates = templates,
                activeWorkout = activeObj?.let { WearActiveWorkout.fromJson(it) },
                updatedAtMs = json.optLong("updatedAtMs", 0L),
            )
        }
    }
}

// ---------------------------------------------------------------------------
// 3. Coffee Picker (with all 6 CoffeeRegistry defaults)
// ---------------------------------------------------------------------------

data class WearCoffeeLayer(
    val id: String,
    val name: String,
    val colorArgb: Long,
    val partsRatio: Double,
    val unitLabel: String,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id)
        put("name", name)
        put("color", colorArgb)
        put("partsRatio", partsRatio)
        put("unitLabel", unitLabel)
    }

    companion object {
        fun fromJson(json: JSONObject): WearCoffeeLayer = WearCoffeeLayer(
            id = json.optString("id"),
            name = json.optString("name"),
            colorArgb = json.optLong("color", 0xFF3E2723L),
            partsRatio = json.optDouble("partsRatio", 1.0),
            unitLabel = json.optString("unitLabel", ""),
        )
    }
}

data class WearBrewStep(
    val index: Int,
    val title: String,
    val description: String,
    val durationSeconds: Int? = null,
    val targetTemperatureCelsius: Int? = null,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("index", index)
        put("title", title)
        put("description", description)
        if (durationSeconds != null) put("durationSeconds", durationSeconds)
        if (targetTemperatureCelsius != null) put("targetTemperatureCelsius", targetTemperatureCelsius)
    }

    companion object {
        fun fromJson(json: JSONObject): WearBrewStep = WearBrewStep(
            index = json.optInt("index", 1),
            title = json.optString("title"),
            description = json.optString("description"),
            durationSeconds = if (json.has("durationSeconds") && !json.isNull("durationSeconds")) {
                json.optInt("durationSeconds")
            } else {
                null
            },
            targetTemperatureCelsius = if (json.has("targetTemperatureCelsius") && !json.isNull("targetTemperatureCelsius")) {
                json.optInt("targetTemperatureCelsius")
            } else {
                null
            },
        )
    }
}

data class WearCoffeeRecipe(
    val id: String,
    val displayName: String,
    val description: String,
    val defaultYieldMl: Int = 240,
    val layers: List<WearCoffeeLayer>,
    val brewSteps: List<WearBrewStep>,
) {
    fun scaledLayerMl(layer: WearCoffeeLayer, yieldMl: Int): Int {
        val totalParts = layers.sumOf { it.partsRatio }.coerceAtLeast(0.001)
        return ((yieldMl * layer.partsRatio) / totalParts).toInt().coerceAtLeast(1)
    }

    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id)
        put("displayName", displayName)
        put("description", description)
        put("defaultYieldMl", defaultYieldMl)
        put("layers", JSONArray().apply { layers.forEach { put(it.toJson()) } })
        put("brewSteps", JSONArray().apply { brewSteps.forEach { put(it.toJson()) } })
    }

    companion object {
        fun fromJson(json: JSONObject): WearCoffeeRecipe {
            val layersArr = json.optJSONArray("layers") ?: JSONArray()
            val layers = buildList(layersArr.length()) {
                for (i in 0 until layersArr.length()) {
                    layersArr.optJSONObject(i)?.let { add(WearCoffeeLayer.fromJson(it)) }
                }
            }
            val stepsArr = json.optJSONArray("brewSteps") ?: JSONArray()
            val steps = buildList(stepsArr.length()) {
                for (i in 0 until stepsArr.length()) {
                    stepsArr.optJSONObject(i)?.let { add(WearBrewStep.fromJson(it)) }
                }
            }
            return WearCoffeeRecipe(
                id = json.optString("id"),
                displayName = json.optString("displayName", json.optString("name", "Coffee")),
                description = json.optString("description", ""),
                defaultYieldMl = json.optInt("defaultYieldMl", 240),
                layers = layers,
                brewSteps = steps,
            )
        }
    }
}

data class WearCoffeeState(
    val recipes: List<WearCoffeeRecipe> = WearCoffeeDefaults.recipes,
    val selectedRecipeId: String = "latte",
    val selectedYieldMl: Int = 240,
    val activeStepIndex: Int = 0,
    val activeTimerEndsAtMs: Long? = null,
    val activeTimerTotalSeconds: Int? = null,
    val updatedAtMs: Long = 0L,
) {
    val selectedRecipe: WearCoffeeRecipe
        get() = recipes.firstOrNull { it.id == selectedRecipeId } ?: recipes.first()

    val currentStep: WearBrewStep?
        get() = selectedRecipe.brewSteps.getOrNull(activeStepIndex)

    fun toJson(): JSONObject = JSONObject().apply {
        put("selectedRecipeId", selectedRecipeId)
        put("selectedYieldMl", selectedYieldMl)
        put("activeStepIndex", activeStepIndex)
        if (activeTimerEndsAtMs != null) put("activeTimerEndsAtMs", activeTimerEndsAtMs)
        if (activeTimerTotalSeconds != null) put("activeTimerTotalSeconds", activeTimerTotalSeconds)
        put("updatedAtMs", updatedAtMs)
        put("recipes", JSONArray().apply { recipes.forEach { put(it.toJson()) } })
    }

    companion object {
        fun fromJson(json: JSONObject): WearCoffeeState {
            val arr = json.optJSONArray("recipes") ?: JSONArray()
            val list = buildList(arr.length()) {
                for (i in 0 until arr.length()) {
                    arr.optJSONObject(i)?.let { add(WearCoffeeRecipe.fromJson(it)) }
                }
            }.ifEmpty { WearCoffeeDefaults.recipes }
            val selId = json.optString("selectedRecipeId", list.first().id)
            val selRecipe = list.firstOrNull { it.id == selId } ?: list.first()
            return WearCoffeeState(
                recipes = list,
                selectedRecipeId = selRecipe.id,
                selectedYieldMl = json.optInt("selectedYieldMl", selRecipe.defaultYieldMl),
                activeStepIndex = json.optInt("activeStepIndex", 0),
                activeTimerEndsAtMs = if (json.has("activeTimerEndsAtMs") && !json.isNull("activeTimerEndsAtMs")) {
                    json.optLong("activeTimerEndsAtMs").takeIf { it > 0L }
                } else null,
                activeTimerTotalSeconds = if (json.has("activeTimerTotalSeconds") && !json.isNull("activeTimerTotalSeconds")) {
                    json.optInt("activeTimerTotalSeconds").takeIf { it > 0 }
                } else null,
                updatedAtMs = json.optLong("updatedAtMs", 0L),
            )
        }
    }
}

object WearCoffeeDefaults {
    val recipes: List<WearCoffeeRecipe> = listOf(
        WearCoffeeRecipe(
            id = "latte",
            displayName = "Latte",
            description = "A smooth espresso drink with steamed milk and a thin layer of microfoam.",
            defaultYieldMl = 240,
            layers = listOf(
                WearCoffeeLayer("espresso", "Espresso", 0xFF3E2723L, 1.0, "1x Espresso"),
                WearCoffeeLayer("milk", "Milk", 0xFFFFF3E0L, 3.0, "3x Milk"),
                WearCoffeeLayer("foam", "Foam", 0xFFECEFF1L, 0.5, "0.5x Foam"),
            ),
            brewSteps = listOf(
                WearBrewStep(1, "Grind beans", "Grind 18g of fine espresso-grade coffee beans.", 15),
                WearBrewStep(2, "Pull espresso", "Extract a 36ml double shot.", 30),
                WearBrewStep(3, "Steam milk", "Steam milk to 65 C with silky microfoam.", 45, 65),
                WearBrewStep(4, "Pour and serve", "Pour milk over the espresso and finish with foam."),
            ),
        ),
        WearCoffeeRecipe(
            id = "cappuccino",
            displayName = "Cappuccino",
            description = "Equal parts espresso, steamed milk, and rich foam.",
            defaultYieldMl = 240,
            layers = listOf(
                WearCoffeeLayer("espresso", "Espresso", 0xFF3E2723L, 1.0, "1x Espresso"),
                WearCoffeeLayer("milk", "Milk", 0xFFFFF3E0L, 1.0, "1x Milk"),
                WearCoffeeLayer("foam", "Foam", 0xFFECEFF1L, 1.0, "1x Foam"),
            ),
            brewSteps = listOf(
                WearBrewStep(1, "Pull espresso", "Extract a double shot into a small cup.", 30),
                WearBrewStep(2, "Steam milk", "Steam an equal amount of milk to about 60-65 C.", 30, 62),
                WearBrewStep(3, "Finish with foam", "Pour the milk and spoon a generous layer of foam on top."),
            ),
        ),
        WearCoffeeRecipe(
            id = "espresso",
            displayName = "Espresso",
            description = "A concentrated shot for when you want coffee with no milk or extras.",
            defaultYieldMl = 36,
            layers = listOf(
                WearCoffeeLayer("espresso", "Espresso", 0xFF3E2723L, 1.0, "1x Espresso"),
            ),
            brewSteps = listOf(
                WearBrewStep(1, "Grind beans", "Grind a fine espresso dose, around 18g.", 15),
                WearBrewStep(2, "Pull the shot", "Extract around 36ml into a warmed cup.", 30),
            ),
        ),
        WearCoffeeRecipe(
            id = "cortado",
            displayName = "Cortado",
            description = "A short, balanced drink with equal parts espresso and warm milk.",
            defaultYieldMl = 120,
            layers = listOf(
                WearCoffeeLayer("espresso", "Espresso", 0xFF3E2723L, 1.0, "1x Espresso"),
                WearCoffeeLayer("warm_milk", "Warm milk", 0xFFFFF3E0L, 1.0, "1x Milk"),
            ),
            brewSteps = listOf(
                WearBrewStep(1, "Pull espresso", "Extract a double shot into a small glass.", 30),
                WearBrewStep(2, "Warm milk", "Steam or warm an equal volume of milk to about 55-60 C.", 30, 58),
                WearBrewStep(3, "Combine", "Pour the warm milk into the espresso."),
            ),
        ),
        WearCoffeeRecipe(
            id = "mocha",
            displayName = "Mocha",
            description = "Espresso and steamed milk with cocoa for a chocolate-forward cup.",
            defaultYieldMl = 240,
            layers = listOf(
                WearCoffeeLayer("espresso", "Espresso", 0xFF3E2723L, 1.0, "1x Espresso"),
                WearCoffeeLayer("cocoa", "Cocoa", 0xFF6D4C41L, 0.25, "0.25x Cocoa"),
                WearCoffeeLayer("milk", "Milk", 0xFFFFF3E0L, 3.0, "3x Milk"),
                WearCoffeeLayer("foam", "Foam", 0xFFECEFF1L, 0.5, "0.5x Foam"),
            ),
            brewSteps = listOf(
                WearBrewStep(1, "Make cocoa paste", "Stir cocoa powder with a splash of hot water until smooth."),
                WearBrewStep(2, "Pull espresso", "Extract a double shot over the cocoa paste.", 30),
                WearBrewStep(3, "Steam milk", "Steam milk to 65 C with a small amount of foam.", 45, 65),
                WearBrewStep(4, "Pour and serve", "Add the milk, stir, and finish with foam."),
            ),
        ),
        WearCoffeeRecipe(
            id = "cocoa-latte",
            displayName = "Cocoa Latte",
            description = "A gentle latte with cocoa mixed into the espresso base.",
            defaultYieldMl = 240,
            layers = listOf(
                WearCoffeeLayer("espresso", "Espresso", 0xFF3E2723L, 1.0, "1x Espresso"),
                WearCoffeeLayer("cocoa", "Cocoa", 0xFF8D6E63L, 0.2, "0.2x Cocoa"),
                WearCoffeeLayer("milk", "Milk", 0xFFFFF3E0L, 3.0, "3x Milk"),
            ),
            brewSteps = listOf(
                WearBrewStep(1, "Mix cocoa", "Stir cocoa powder into the freshly pulled espresso.", 30),
                WearBrewStep(2, "Steam milk", "Steam milk to 65 C with silky microfoam.", 45, 65),
                WearBrewStep(3, "Pour and serve", "Pour the milk slowly into the cocoa espresso."),
            ),
        ),
    )
}

// ---------------------------------------------------------------------------
// 4. Food Tracker
// ---------------------------------------------------------------------------

enum class WearMealType(val wireValue: String, val label: String) {
    BREAKFAST("breakfast", "Breakfast"),
    LUNCH("lunch", "Lunch"),
    DINNER("dinner", "Dinner"),
    SNACK("snack", "Snack");

    fun next(): WearMealType = entries[(ordinal + 1) % entries.size]

    companion object {
        fun fromWire(value: String?): WearMealType =
            entries.firstOrNull { it.wireValue.equals(value, ignoreCase = true) } ?: defaultForCurrentHour()

        fun defaultForCurrentHour(hour: Int = java.util.Calendar.getInstance().get(java.util.Calendar.HOUR_OF_DAY)): WearMealType =
            when {
                hour < 11 -> BREAKFAST
                hour < 15 -> LUNCH
                hour < 21 -> DINNER
                else -> SNACK
            }
    }
}

data class WearFoodItem(
    val id: String,
    val name: String,
    val defaultServingGrams: Double = 100.0,
    val kcalPerServing: Double = 0.0,
    val proteinPerServing: Double = 0.0,
    val carbsPerServing: Double = 0.0,
    val fatPerServing: Double = 0.0,
    val isFavorite: Boolean = false,
) {
    fun toJson(): JSONObject = JSONObject().apply {
        put("id", id)
        put("name", name)
        put("defaultServingGrams", defaultServingGrams)
        put("kcalPerServing", kcalPerServing)
        put("proteinPerServing", proteinPerServing)
        put("carbsPerServing", carbsPerServing)
        put("fatPerServing", fatPerServing)
        put("isFavorite", isFavorite)
    }

    companion object {
        fun fromJson(json: JSONObject): WearFoodItem {
            val servingGrams = json.optDouble("defaultServingGrams", 100.0).coerceAtLeast(1.0)
            val factor = servingGrams / 100.0
            val kcal = if (json.has("kcalPerServing")) json.optDouble("kcalPerServing", 0.0)
            else json.optDouble("kcalPer100g", 0.0) * factor
            val protein = if (json.has("proteinPerServing")) json.optDouble("proteinPerServing", 0.0)
            else json.optDouble("proteinPer100g", 0.0) * factor
            val carbs = if (json.has("carbsPerServing")) json.optDouble("carbsPerServing", 0.0)
            else json.optDouble("carbsPer100g", 0.0) * factor
            val fat = if (json.has("fatPerServing")) json.optDouble("fatPerServing", 0.0)
            else json.optDouble("fatPer100g", 0.0) * factor
            return WearFoodItem(
                id = json.optString("id"),
                name = json.optString("name"),
                defaultServingGrams = servingGrams,
                kcalPerServing = kcal,
                proteinPerServing = protein,
                carbsPerServing = carbs,
                fatPerServing = fat,
                isFavorite = json.optBoolean("isFavorite", false),
            )
        }
    }
}

data class WearFoodState(
    val totalKcal: Int = 0,
    val dailyKcalGoal: Int = 2000,
    val totalProteinGrams: Int = 0,
    val proteinGoalGrams: Int = 160,
    val totalCarbsGrams: Int = 0,
    val carbsGoalGrams: Int = 225,
    val totalFatGrams: Int = 0,
    val fatGoalGrams: Int = 80,
    val totalWaterMl: Int = 0,
    val waterGoalMl: Int = 2000,
    val totalCaffeineMg: Int = 0,
    val favorites: List<WearFoodItem> = emptyList(),
    val recents: List<WearFoodItem> = emptyList(),
    val selectedMealType: WearMealType = WearMealType.defaultForCurrentHour(),
    val updatedAtMs: Long = 0L,
) {
    val remainingKcal: Int get() = dailyKcalGoal - totalKcal
    val isOverTarget: Boolean get() = totalKcal > dailyKcalGoal
    val goalProgress: Float
        get() = if (dailyKcalGoal <= 0) 0f else (totalKcal.toFloat() / dailyKcalGoal.toFloat()).coerceAtLeast(0f)

    fun toJson(): JSONObject = JSONObject().apply {
        put("totalKcal", totalKcal)
        put("dailyKcalGoal", dailyKcalGoal)
        put("totalProteinGrams", totalProteinGrams)
        put("proteinGoalGrams", proteinGoalGrams)
        put("totalCarbsGrams", totalCarbsGrams)
        put("carbsGoalGrams", carbsGoalGrams)
        put("totalFatGrams", totalFatGrams)
        put("fatGoalGrams", fatGoalGrams)
        put("totalWaterMl", totalWaterMl)
        put("waterGoalMl", waterGoalMl)
        put("totalCaffeineMg", totalCaffeineMg)
        put("selectedMealType", selectedMealType.wireValue)
        put("updatedAtMs", updatedAtMs)
        put("favorites", JSONArray().apply { favorites.forEach { put(it.toJson()) } })
        put("recents", JSONArray().apply { recents.forEach { put(it.toJson()) } })
    }

    companion object {
        fun fromJson(json: JSONObject): WearFoodState {
            fun parseFoodList(key: String, favFlag: Boolean): List<WearFoodItem> {
                val arr = json.optJSONArray(key) ?: return emptyList()
                return buildList(arr.length()) {
                    for (i in 0 until arr.length()) {
                        arr.optJSONObject(i)?.let {
                            val item = WearFoodItem.fromJson(it)
                            add(if (favFlag) item.copy(isFavorite = true) else item)
                        }
                    }
                }
            }
            return WearFoodState(
                totalKcal = json.optInt("totalKcal", 0),
                dailyKcalGoal = json.optInt("effectiveDailyKcalGoal", json.optInt("dailyKcalGoal", 2000)),
                totalProteinGrams = json.optInt("totalProteinGrams", 0),
                proteinGoalGrams = json.optInt("proteinGoalGrams", 160),
                totalCarbsGrams = json.optInt("totalCarbsGrams", 0),
                carbsGoalGrams = json.optInt("carbsGoalGrams", 225),
                totalFatGrams = json.optInt("totalFatGrams", 0),
                fatGoalGrams = json.optInt("fatGoalGrams", 80),
                totalWaterMl = json.optInt("totalWaterMl", 0),
                waterGoalMl = json.optInt("waterGoalMl", 2000),
                totalCaffeineMg = json.optInt("totalCaffeineMg", 0),
                favorites = parseFoodList("favorites", favFlag = true),
                recents = parseFoodList("recents", favFlag = false),
                selectedMealType = WearMealType.fromWire(json.optString("selectedMealType", "")),
                updatedAtMs = json.optLong("updatedAtMs", 0L),
            )
        }
    }
}
