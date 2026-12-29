package com.kianhamidi.housekeepr.wear.data

import android.content.Context
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.flow.MutableStateFlow
import kotlinx.coroutines.flow.StateFlow
import kotlinx.coroutines.flow.asStateFlow
import kotlinx.coroutines.launch
import org.json.JSONObject
import java.util.UUID

/**
 * App-scoped, offline-first repository backing all Wear OS Compose screens,
 * ProtoLayout Tiles, and Watch Face Complications.
 */
class WearRepository private constructor(private val appContext: Context) {

    private val scope = CoroutineScope(SupervisorJob() + Dispatchers.IO)
    private val localStore = WearLocalStore(appContext)
    private val dataLayerClient = WearDataLayerClient(appContext)

    private val _syncMeta = MutableStateFlow(WearSyncMeta())
    val syncMeta: StateFlow<WearSyncMeta> = _syncMeta.asStateFlow()

    private val _shoppingState = MutableStateFlow(WearShoppingState())
    val shoppingState: StateFlow<WearShoppingState> = _shoppingState.asStateFlow()

    private val _openGymState = MutableStateFlow(WearOpenGymState())
    val openGymState: StateFlow<WearOpenGymState> = _openGymState.asStateFlow()

    private val _coffeeState = MutableStateFlow(WearCoffeeState())
    val coffeeState: StateFlow<WearCoffeeState> = _coffeeState.asStateFlow()

    private val _foodState = MutableStateFlow(WearFoodState())
    val foodState: StateFlow<WearFoodState> = _foodState.asStateFlow()

    @Volatile
    private var initialized = false

    /** Optional hook registered by Tiles/Complications to trigger system surface refreshes. */
    @Volatile
    var onSurfaceRefreshRequested: ((module: String) -> Unit)? = null

    fun ensureInitialized() {
        if (initialized) return
        synchronized(this) {
            if (initialized) return
            initialized = true
        }
        scope.launch {
            _syncMeta.value = localStore.loadMeta()
            _shoppingState.value = localStore.loadShopping()
            _openGymState.value = localStore.loadOpenGym()
            _coffeeState.value = localStore.loadCoffee()
            _foodState.value = localStore.loadFood()

            val outbox = localStore.loadOutbox()
            val connected = dataLayerClient.isPhoneConnected()
            updateMeta(_syncMeta.value.copy(isPhoneConnected = connected, pendingMutationsCount = outbox.size))

            // Hydrate any DataClient snapshots already cached by Play Services.
            val snapshots = dataLayerClient.readAllCachedSnapshots()
            snapshots.forEach { (path, json) -> applyIncomingSnapshot(path, json) }

            // Flush any queued offline mutations when connected.
            if (connected && outbox.isNotEmpty()) {
                flushOutbox()
            }
        }
    }

    // -----------------------------------------------------------------------
    // Incoming Snapshot Hydration (Phone -> Watch)
    // -----------------------------------------------------------------------

    suspend fun applyIncomingSnapshot(path: String, jsonString: String) {
        val json = runCatching { JSONObject(jsonString) }.getOrNull() ?: return
        val now = System.currentTimeMillis()
        when (path) {
            WearDataPaths.META -> {
                val incoming = WearSyncMeta.fromJson(json)
                updateMeta(
                    _syncMeta.value.copy(
                        householdReady = incoming.householdReady,
                        isPhoneConnected = true,
                        lastSyncedAtMs = if (incoming.lastSyncedAtMs > 0L) incoming.lastSyncedAtMs else now,
                    ),
                )
            }

            WearDataPaths.SHOPPING -> {
                val incoming = WearShoppingState.fromJson(json)
                _shoppingState.value = incoming
                localStore.saveShopping(incoming)
                markSynced(now)
                requestSurfaceRefresh("shopping")
            }

            WearDataPaths.OPENGYM_TEMPLATES -> {
                val incoming = WearOpenGymState.fromJson(json)
                val merged = _openGymState.value.copy(
                    templates = incoming.templates,
                    updatedAtMs = now,
                )
                _openGymState.value = merged
                localStore.saveOpenGym(merged)
                markSynced(now)
                requestSurfaceRefresh("opengym")
            }

            WearDataPaths.OPENGYM_ACTIVE -> {
                val isCleared = json.optBoolean("cleared", false) || !json.optBoolean("active", true)
                val active = if (isCleared) null else WearActiveWorkout.fromJson(json)
                val merged = _openGymState.value.copy(activeWorkout = active, updatedAtMs = now)
                _openGymState.value = merged
                localStore.saveOpenGym(merged)
                markSynced(now)
                requestSurfaceRefresh("opengym")
            }

            WearDataPaths.COFFEE -> {
                val incoming = WearCoffeeState.fromJson(json)
                val merged = incoming.copy(
                    selectedRecipeId = _coffeeState.value.selectedRecipeId.takeIf { id ->
                        incoming.recipes.any { it.id == id }
                    } ?: incoming.selectedRecipeId,
                )
                _coffeeState.value = merged
                localStore.saveCoffee(merged)
                markSynced(now)
                requestSurfaceRefresh("coffee")
            }

            WearDataPaths.FOOD -> {
                val incoming = WearFoodState.fromJson(json)
                val merged = incoming.copy(selectedMealType = _foodState.value.selectedMealType)
                _foodState.value = merged
                localStore.saveFood(merged)
                markSynced(now)
                requestSurfaceRefresh("food")
            }
        }
    }

    // -----------------------------------------------------------------------
    // 1. Shopping Mutations
    // -----------------------------------------------------------------------

    fun toggleGroceryItem(itemId: String) {
        val current = _shoppingState.value
        val target = current.items.firstOrNull { it.id == itemId } ?: return
        val newChecked = !target.checked
        val now = System.currentTimeMillis()
        val updatedItems = current.items.map { item ->
            if (item.id == itemId) {
                item.copy(checked = newChecked, updatedAtMs = now)
            } else {
                item
            }
        }
        val nextState = current.copy(items = updatedItems, updatedAtMs = now)
        _shoppingState.value = nextState
        scope.launch {
            localStore.saveShopping(nextState)
            enqueueMutation(
                module = "shopping",
                pathPrefix = WearDataPaths.MUTATION_SHOPPING_PREFIX,
                payload = JSONObject().apply {
                    put("action", "toggle")
                    put("itemId", itemId)
                    put("checked", newChecked)
                    put("updatedAtMs", now)
                },
            )
            requestSurfaceRefresh("shopping")
        }
    }

    fun updateGroceryQuantity(itemId: String, quantity: Double) {
        val clamped = quantity.coerceIn(0.5, 99.0)
        val current = _shoppingState.value
        val now = System.currentTimeMillis()
        val updatedItems = current.items.map { item ->
            if (item.id == itemId) item.copy(quantity = clamped, updatedAtMs = now) else item
        }
        val nextState = current.copy(items = updatedItems, updatedAtMs = now)
        _shoppingState.value = nextState
        scope.launch {
            localStore.saveShopping(nextState)
            enqueueMutation(
                module = "shopping",
                pathPrefix = WearDataPaths.MUTATION_SHOPPING_PREFIX,
                payload = JSONObject().apply {
                    put("action", "update_quantity")
                    put("itemId", itemId)
                    put("quantity", clamped)
                    put("updatedAtMs", now)
                },
            )
            requestSurfaceRefresh("shopping")
        }
    }

    fun addGroceryItem(name: String, quantity: Double = 1.0, unit: String = "") {
        val trimmed = name.trim()
        if (trimmed.isEmpty()) return
        val now = System.currentTimeMillis()
        val newItem = WearGroceryItem(
            id = "wear_${UUID.randomUUID()}",
            name = trimmed,
            quantity = quantity.coerceIn(1.0, 99.0),
            unit = unit,
            checked = false,
            updatedAtMs = now,
        )
        val nextState = _shoppingState.value.copy(
            items = listOf(newItem) + _shoppingState.value.items,
            updatedAtMs = now,
        )
        _shoppingState.value = nextState
        scope.launch {
            localStore.saveShopping(nextState)
            enqueueMutation(
                module = "shopping",
                pathPrefix = WearDataPaths.MUTATION_SHOPPING_PREFIX,
                payload = JSONObject().apply {
                    put("action", "add")
                    put("id", newItem.id)
                    put("name", newItem.name)
                    put("quantity", newItem.quantity)
                    put("unit", newItem.unit)
                    put("updatedAtMs", now)
                },
            )
            requestSurfaceRefresh("shopping")
        }
    }

    // -----------------------------------------------------------------------
    // 2. OpenGym Mutations
    // -----------------------------------------------------------------------

    fun startWorkout(templateId: String?) {
        val now = System.currentTimeMillis()
        val template = _openGymState.value.templates.firstOrNull { it.id == templateId }
        val workoutName = template?.name ?: "Quick Workout"
        val defaultRest = template?.defaultRestSeconds ?: 90
        val defaultSets = listOf(
            WearWorkoutSet(
                exerciseId = "ex_1",
                exerciseName = template?.primaryExerciseName?.ifBlank { "Exercise 1" } ?: "Exercise 1",
                setNumber = 1,
                totalSetsForExercise = 3,
                weightKg = 20.0,
                reps = 10,
                restSeconds = defaultRest,
            ),
            WearWorkoutSet(
                exerciseId = "ex_1",
                exerciseName = template?.primaryExerciseName?.ifBlank { "Exercise 1" } ?: "Exercise 1",
                setNumber = 2,
                totalSetsForExercise = 3,
                weightKg = 20.0,
                reps = 10,
                restSeconds = defaultRest,
            ),
            WearWorkoutSet(
                exerciseId = "ex_1",
                exerciseName = template?.primaryExerciseName?.ifBlank { "Exercise 1" } ?: "Exercise 1",
                setNumber = 3,
                totalSetsForExercise = 3,
                weightKg = 20.0,
                reps = 10,
                restSeconds = defaultRest,
            ),
        )
        val active = WearActiveWorkout(
            workoutId = "wear_wo_${UUID.randomUUID()}",
            workoutName = workoutName,
            startedAtMs = now,
            restTotalSeconds = defaultRest,
            currentSetIndex = 0,
            completedSetsCount = 0,
            totalSetsCount = defaultSets.size,
            sets = defaultSets,
        )
        val nextState = _openGymState.value.copy(activeWorkout = active, updatedAtMs = now)
        _openGymState.value = nextState
        scope.launch {
            localStore.saveOpenGym(nextState)
            enqueueMutation(
                module = "opengym",
                pathPrefix = WearDataPaths.MUTATION_OPENGYM_PREFIX,
                payload = JSONObject().apply {
                    put("action", "start_workout")
                    put("templateId", templateId ?: "")
                    put("workoutName", workoutName)
                    put("startedAtMs", now)
                },
            )
            requestSurfaceRefresh("opengym")
        }
    }

    fun adjustCurrentSet(weightKgDelta: Double = 0.0, repsDelta: Int = 0) {
        val active = _openGymState.value.activeWorkout ?: return
        val idx = active.currentSetIndex
        val currentSet = active.sets.getOrNull(idx) ?: return
        val updatedSet = currentSet.copy(
            weightKg = (currentSet.weightKg + weightKgDelta).coerceAtLeast(0.0),
            reps = (currentSet.reps + repsDelta).coerceIn(1, 200),
        )
        val updatedSets = active.sets.toMutableList().apply { this[idx] = updatedSet }
        val nextActive = active.copy(sets = updatedSets)
        persistOpenGymActive(nextActive)
    }

    fun completeCurrentSet() {
        val active = _openGymState.value.activeWorkout ?: return
        val idx = active.currentSetIndex
        val currentSet = active.sets.getOrNull(idx) ?: return
        val now = System.currentTimeMillis()

        val completedSet = currentSet.copy(isCompleted = true)
        val updatedSets = active.sets.toMutableList().apply { this[idx] = completedSet }
        val nextIdx = (idx + 1).coerceAtMost((updatedSets.size - 1).coerceAtLeast(0))
        val restSec = currentSet.restSeconds.coerceAtLeast(15)
        val hasMoreSets = updatedSets.any { !it.isCompleted }

        val nextActive = active.copy(
            sets = updatedSets,
            currentSetIndex = nextIdx,
            completedSetsCount = updatedSets.count { it.isCompleted },
            totalVolumeKg = active.totalVolumeKg + (completedSet.weightKg * completedSet.reps),
            restEndsAtMs = if (hasMoreSets) now + (restSec * 1000L) else null,
            restTotalSeconds = restSec,
        )
        persistOpenGymActive(nextActive)
        scope.launch {
            enqueueMutation(
                module = "opengym",
                pathPrefix = WearDataPaths.MUTATION_OPENGYM_PREFIX,
                payload = JSONObject().apply {
                    put("action", "complete_next_set")
                    put("exerciseId", completedSet.exerciseId)
                    put("setNumber", completedSet.setNumber)
                    put("weightKg", completedSet.weightKg)
                    put("reps", completedSet.reps)
                    put("updatedAtMs", now)
                },
            )
        }
    }

    fun addRestSeconds(deltaSeconds: Int) {
        val active = _openGymState.value.activeWorkout ?: return
        val now = System.currentTimeMillis()
        val baseEnds = (active.restEndsAtMs ?: now).coerceAtLeast(now)
        val newEnds = (baseEnds + deltaSeconds * 1000L).coerceAtLeast(now)
        val newTotal = (active.restTotalSeconds + deltaSeconds).coerceAtLeast(15)
        persistOpenGymActive(active.copy(restEndsAtMs = newEnds, restTotalSeconds = newTotal))
        scope.launch {
            enqueueMutation(
                module = "opengym",
                pathPrefix = WearDataPaths.MUTATION_OPENGYM_PREFIX,
                payload = JSONObject().apply {
                    put("action", "add_rest")
                    put("deltaSeconds", deltaSeconds)
                    put("updatedAtMs", now)
                },
            )
        }
    }

    fun skipRest() {
        val active = _openGymState.value.activeWorkout ?: return
        val now = System.currentTimeMillis()
        persistOpenGymActive(active.copy(restEndsAtMs = null))
        scope.launch {
            enqueueMutation(
                module = "opengym",
                pathPrefix = WearDataPaths.MUTATION_OPENGYM_PREFIX,
                payload = JSONObject().apply {
                    put("action", "skip_rest")
                    put("updatedAtMs", now)
                },
            )
        }
    }

    fun togglePauseWorkout() {
        val active = _openGymState.value.activeWorkout ?: return
        val now = System.currentTimeMillis()
        val nextActive = if (active.isPaused) {
            val pausedDuration = active.pausedAtMs?.let { (now - it).coerceAtLeast(0L) } ?: 0L
            active.copy(
                isPaused = false,
                pausedAtMs = null,
                accumulatedPausedMs = active.accumulatedPausedMs + pausedDuration,
            )
        } else {
            active.copy(isPaused = true, pausedAtMs = now)
        }
        persistOpenGymActive(nextActive)
        scope.launch {
            enqueueMutation(
                module = "opengym",
                pathPrefix = WearDataPaths.MUTATION_OPENGYM_PREFIX,
                payload = JSONObject().apply {
                    put("action", "toggle_pause")
                    put("isPaused", nextActive.isPaused)
                    put("updatedAtMs", now)
                },
            )
        }
    }

    fun finishWorkout() {
        val active = _openGymState.value.activeWorkout ?: return
        val now = System.currentTimeMillis()
        val nextState = _openGymState.value.copy(activeWorkout = null, updatedAtMs = now)
        _openGymState.value = nextState
        scope.launch {
            localStore.saveOpenGym(nextState)
            enqueueMutation(
                module = "opengym",
                pathPrefix = WearDataPaths.MUTATION_OPENGYM_PREFIX,
                payload = JSONObject().apply {
                    put("action", "finish_workout")
                    put("workout", active.toJson())
                    put("finishedAtMs", now)
                },
            )
            requestSurfaceRefresh("opengym")
        }
    }

    private fun persistOpenGymActive(active: WearActiveWorkout) {
        val now = System.currentTimeMillis()
        val nextState = _openGymState.value.copy(activeWorkout = active, updatedAtMs = now)
        _openGymState.value = nextState
        scope.launch {
            localStore.saveOpenGym(nextState)
            requestSurfaceRefresh("opengym")
        }
    }

    // -----------------------------------------------------------------------
    // 3. Coffee Picker Actions (Local-First)
    // -----------------------------------------------------------------------

    fun selectCoffeeRecipe(recipeId: String) {
        val current = _coffeeState.value
        val recipe = current.recipes.firstOrNull { it.id == recipeId } ?: return
        val nextState = current.copy(
            selectedRecipeId = recipe.id,
            selectedYieldMl = recipe.defaultYieldMl,
            activeStepIndex = 0,
            activeTimerEndsAtMs = null,
            activeTimerTotalSeconds = null,
            updatedAtMs = System.currentTimeMillis(),
        )
        _coffeeState.value = nextState
        scope.launch {
            localStore.saveCoffee(nextState)
            requestSurfaceRefresh("coffee")
        }
    }

    fun spinCoffeeRecipe(): WearCoffeeRecipe {
        val current = _coffeeState.value
        val candidates = current.recipes.filter { it.id != current.selectedRecipeId }.ifEmpty { current.recipes }
        val picked = candidates.random()
        selectCoffeeRecipe(picked.id)
        return picked
    }

    fun setCoffeeYieldMl(yieldMl: Int) {
        val clamped = yieldMl.coerceIn(30, 480)
        val nextState = _coffeeState.value.copy(
            selectedYieldMl = clamped,
            updatedAtMs = System.currentTimeMillis(),
        )
        _coffeeState.value = nextState
        scope.launch {
            localStore.saveCoffee(nextState)
            requestSurfaceRefresh("coffee")
        }
    }

    fun advanceCoffeeStep(stepIndex: Int? = null) {
        val current = _coffeeState.value
        val maxIdx = (current.selectedRecipe.brewSteps.size - 1).coerceAtLeast(0)
        val nextIdx = (stepIndex ?: (current.activeStepIndex + 1)).coerceIn(0, maxIdx)
        val nextState = current.copy(
            activeStepIndex = nextIdx,
            activeTimerEndsAtMs = null,
            activeTimerTotalSeconds = null,
            updatedAtMs = System.currentTimeMillis(),
        )
        _coffeeState.value = nextState
        scope.launch {
            localStore.saveCoffee(nextState)
            requestSurfaceRefresh("coffee")
        }
    }

    fun setCoffeeStepTimer(durationSeconds: Int?) {
        val now = System.currentTimeMillis()
        val nextState = _coffeeState.value.copy(
            activeTimerEndsAtMs = durationSeconds?.let { now + it * 1000L },
            activeTimerTotalSeconds = durationSeconds,
            updatedAtMs = now,
        )
        _coffeeState.value = nextState
        scope.launch {
            localStore.saveCoffee(nextState)
            requestSurfaceRefresh("coffee")
        }
    }

    // -----------------------------------------------------------------------
    // 4. Food Tracker Mutations
    // -----------------------------------------------------------------------

    fun cycleFoodMealType() {
        val nextState = _foodState.value.copy(
            selectedMealType = _foodState.value.selectedMealType.next(),
        )
        _foodState.value = nextState
    }

    fun logFoodItem(food: WearFoodItem, multiplier: Double = 1.0, mealType: WearMealType = _foodState.value.selectedMealType) {
        val safeMult = multiplier.coerceIn(0.25, 5.0)
        val addedKcal = (food.kcalPerServing * safeMult).toInt()
        val addedProtein = (food.proteinPerServing * safeMult).toInt()
        val addedCarbs = (food.carbsPerServing * safeMult).toInt()
        val addedFat = (food.fatPerServing * safeMult).toInt()
        val servingGrams = food.defaultServingGrams * safeMult
        val now = System.currentTimeMillis()

        val current = _foodState.value
        val nextState = current.copy(
            totalKcal = current.totalKcal + addedKcal,
            totalProteinGrams = current.totalProteinGrams + addedProtein,
            totalCarbsGrams = current.totalCarbsGrams + addedCarbs,
            totalFatGrams = current.totalFatGrams + addedFat,
            updatedAtMs = now,
        )
        _foodState.value = nextState
        scope.launch {
            localStore.saveFood(nextState)
            enqueueMutation(
                module = "food",
                pathPrefix = WearDataPaths.MUTATION_FOOD_PREFIX,
                payload = JSONObject().apply {
                    put("action", "log_food")
                    put("foodId", food.id)
                    put("foodName", food.name)
                    put("mealType", mealType.wireValue)
                    put("servingGrams", servingGrams)
                    put("kcal", addedKcal)
                    put("proteinGrams", addedProtein)
                    put("carbsGrams", addedCarbs)
                    put("fatGrams", addedFat)
                    put("loggedAtMs", now)
                },
            )
            requestSurfaceRefresh("food")
        }
    }

    fun logQuickKcal(kcal: Int, mealType: WearMealType = _foodState.value.selectedMealType) {
        val safeKcal = kcal.coerceIn(10, 5000)
        val now = System.currentTimeMillis()
        val current = _foodState.value
        val nextState = current.copy(
            totalKcal = current.totalKcal + safeKcal,
            updatedAtMs = now,
        )
        _foodState.value = nextState
        scope.launch {
            localStore.saveFood(nextState)
            enqueueMutation(
                module = "food",
                pathPrefix = WearDataPaths.MUTATION_FOOD_PREFIX,
                payload = JSONObject().apply {
                    put("action", "quick_kcal")
                    put("foodName", "Quick calories")
                    put("mealType", mealType.wireValue)
                    put("kcal", safeKcal)
                    put("loggedAtMs", now)
                },
            )
            requestSurfaceRefresh("food")
        }
    }

    fun logWater(waterMl: Int) {
        val safeMl = waterMl.coerceIn(50, 2000)
        val now = System.currentTimeMillis()
        val current = _foodState.value
        val nextState = current.copy(
            totalWaterMl = current.totalWaterMl + safeMl,
            updatedAtMs = now,
        )
        _foodState.value = nextState
        scope.launch {
            localStore.saveFood(nextState)
            enqueueMutation(
                module = "food",
                pathPrefix = WearDataPaths.MUTATION_FOOD_PREFIX,
                payload = JSONObject().apply {
                    put("action", "log_water")
                    put("waterMl", safeMl)
                    put("label", "Water")
                    put("loggedAtMs", now)
                },
            )
            requestSurfaceRefresh("food")
        }
    }

    fun logCaffeine(caffeineMg: Int, label: String = "Coffee") {
        val safeMg = caffeineMg.coerceIn(10, 500)
        val now = System.currentTimeMillis()
        val current = _foodState.value
        val nextState = current.copy(
            totalCaffeineMg = current.totalCaffeineMg + safeMg,
            updatedAtMs = now,
        )
        _foodState.value = nextState
        scope.launch {
            localStore.saveFood(nextState)
            enqueueMutation(
                module = "food",
                pathPrefix = WearDataPaths.MUTATION_FOOD_PREFIX,
                payload = JSONObject().apply {
                    put("action", "log_caffeine")
                    put("caffeineMg", safeMg)
                    put("label", label)
                    put("loggedAtMs", now)
                },
            )
            requestSurfaceRefresh("food")
        }
    }

    // -----------------------------------------------------------------------
    // Sync & Outbox Helpers
    // -----------------------------------------------------------------------

    fun requestPhoneSync() {
        scope.launch {
            val connected = dataLayerClient.isPhoneConnected()
            updateMeta(_syncMeta.value.copy(isPhoneConnected = connected))
            if (connected) {
                flushOutbox()
                dataLayerClient.requestPhoneSync()
            }
        }
    }

    private suspend fun enqueueMutation(module: String, pathPrefix: String, payload: JSONObject) {
        val id = UUID.randomUUID().toString()
        val mutation = WearPendingMutation(
            id = id,
            module = module,
            path = "$pathPrefix$id",
            payloadJson = payload.toString(),
            createdAtMs = System.currentTimeMillis(),
        )
        val sent = dataLayerClient.sendMutation(mutation)
        if (!sent) {
            val currentOutbox = localStore.loadOutbox() + mutation
            localStore.saveOutbox(currentOutbox)
            updateMeta(_syncMeta.value.copy(isPhoneConnected = false, pendingMutationsCount = currentOutbox.size))
        }
    }

    private suspend fun flushOutbox() {
        val outbox = localStore.loadOutbox()
        if (outbox.isEmpty()) return
        val remaining = mutableListOf<WearPendingMutation>()
        for (mutation in outbox) {
            val sent = dataLayerClient.sendMutation(mutation)
            if (!sent) remaining.add(mutation)
        }
        localStore.saveOutbox(remaining)
        updateMeta(_syncMeta.value.copy(pendingMutationsCount = remaining.size))
    }

    private suspend fun markSynced(nowMs: Long) {
        updateMeta(_syncMeta.value.copy(isPhoneConnected = true, lastSyncedAtMs = nowMs))
    }

    private suspend fun updateMeta(meta: WearSyncMeta) {
        _syncMeta.value = meta
        localStore.saveMeta(meta)
    }

    private fun requestSurfaceRefresh(module: String) {
        onSurfaceRefreshRequested?.invoke(module)
    }

    companion object {
        @Volatile
        private var INSTANCE: WearRepository? = null

        fun getInstance(context: Context): WearRepository {
            return INSTANCE ?: synchronized(this) {
                INSTANCE ?: WearRepository(context.applicationContext).also {
                    INSTANCE = it
                    it.ensureInitialized()
                }
            }
        }
    }
}
