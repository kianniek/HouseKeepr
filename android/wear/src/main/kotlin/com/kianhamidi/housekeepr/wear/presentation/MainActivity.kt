package com.kianhamidi.housekeepr.wear.presentation

import android.content.Intent
import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.mutableStateOf
import androidx.wear.compose.material3.AppScaffold
import androidx.wear.compose.material3.TimeText
import androidx.wear.compose.navigation.SwipeDismissableNavHost
import androidx.wear.compose.navigation.composable
import androidx.wear.compose.navigation.rememberSwipeDismissableNavController
import com.kianhamidi.housekeepr.wear.data.WearRepository
import com.kianhamidi.housekeepr.wear.presentation.coffee.CoffeeBrewStepScreen
import com.kianhamidi.housekeepr.wear.presentation.coffee.CoffeePickerScreen
import com.kianhamidi.housekeepr.wear.presentation.coffee.CoffeeYieldPreviewScreen
import com.kianhamidi.housekeepr.wear.presentation.food.FoodDailyRingScreen
import com.kianhamidi.housekeepr.wear.presentation.food.FoodPortionConfirmScreen
import com.kianhamidi.housekeepr.wear.presentation.food.FoodQuickLogScreen
import com.kianhamidi.housekeepr.wear.presentation.hub.HomeHubScreen
import com.kianhamidi.housekeepr.wear.presentation.opengym.ActiveSetLoggerScreen
import com.kianhamidi.housekeepr.wear.presentation.opengym.RestTimerScreen
import com.kianhamidi.housekeepr.wear.presentation.opengym.WorkoutControlsSummaryScreen
import com.kianhamidi.housekeepr.wear.presentation.opengym.WorkoutPickerScreen
import com.kianhamidi.housekeepr.wear.presentation.shopping.ShoppingListScreen
import com.kianhamidi.housekeepr.wear.presentation.shopping.ShoppingQuickAddScreen
import com.kianhamidi.housekeepr.wear.surfaces.WearSurfaceRefresher
import com.kianhamidi.housekeepr.wear.theme.HouseKeeprWearTheme

class MainActivity : ComponentActivity() {

    private val pendingDeepLinkRoute = mutableStateOf<String?>(null)

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        val repository = WearRepository.getInstance(applicationContext)
        WearSurfaceRefresher.registerWithRepository(applicationContext)
        repository.requestPhoneSync()

        val initialRoute = extractValidStartRoute(intent)
        if (initialRoute != null && initialRoute != WearNavRoutes.HUB) {
            pendingDeepLinkRoute.value = initialRoute
        }

        setContent {
            val navController = rememberSwipeDismissableNavController()
            val deepLink = pendingDeepLinkRoute.value

            LaunchedEffect(deepLink) {
                if (deepLink != null) {
                    pendingDeepLinkRoute.value = null
                    navController.navigate(deepLink) {
                        launchSingleTop = true
                    }
                }
            }

            HouseKeeprWearTheme {
                AppScaffold(
                    timeText = { TimeText() },
                ) {
                    SwipeDismissableNavHost(
                        navController = navController,
                        startDestination = WearNavRoutes.HUB,
                    ) {
                        // S0 — Wear App Launcher / Quick Hub
                        composable(WearNavRoutes.HUB) {
                            HomeHubScreen(
                                repository = repository,
                                onOpenShopping = { navController.navigate(WearNavRoutes.SHOPPING_LIST) },
                                onOpenGym = {
                                    val active = repository.openGymState.value.activeWorkout
                                    val target = when {
                                        active == null -> WearNavRoutes.OPENGYM_PICKER
                                        active.isResting() -> WearNavRoutes.OPENGYM_REST_TIMER
                                        else -> WearNavRoutes.OPENGYM_ACTIVE_SET
                                    }
                                    navController.navigate(target)
                                },
                                onOpenCoffee = { navController.navigate(WearNavRoutes.COFFEE_PICKER) },
                                onOpenFood = { navController.navigate(WearNavRoutes.FOOD_RING) },
                                onRequestSync = { repository.requestPhoneSync() },
                            )
                        }

                        // S1 — Shopping List Screen
                        composable(WearNavRoutes.SHOPPING_LIST) {
                            ShoppingListScreen(
                                repository = repository,
                                onQuickAdd = { navController.navigate(WearNavRoutes.SHOPPING_ADD_QTY) },
                                onEditQuantity = { itemId ->
                                    navController.navigate(WearNavRoutes.shoppingQtyRoute(itemId))
                                },
                            )
                        }

                        // S2 — Shopping Quick-Add (mode A: no itemId)
                        composable(WearNavRoutes.SHOPPING_ADD_QTY) {
                            ShoppingQuickAddScreen(
                                repository = repository,
                                itemId = null,
                                onDone = { navController.popBackStack() },
                            )
                        }

                        // S2 — Shopping Quantity Adjust (mode B: with itemId)
                        composable(WearNavRoutes.SHOPPING_ADD_QTY_ARG) { backStackEntry ->
                            val itemId = backStackEntry.arguments?.getString("itemId")
                            ShoppingQuickAddScreen(
                                repository = repository,
                                itemId = itemId,
                                onDone = { navController.popBackStack() },
                            )
                        }

                        // S3 — OpenGym Workout Picker
                        composable(WearNavRoutes.OPENGYM_PICKER) {
                            WorkoutPickerScreen(
                                repository = repository,
                                onStartTemplate = {
                                    navController.navigate(WearNavRoutes.OPENGYM_ACTIVE_SET)
                                },
                                onResumeActive = {
                                    val active = repository.openGymState.value.activeWorkout
                                    val dest = if (active?.isResting() == true) {
                                        WearNavRoutes.OPENGYM_REST_TIMER
                                    } else {
                                        WearNavRoutes.OPENGYM_ACTIVE_SET
                                    }
                                    navController.navigate(dest)
                                },
                                onQuickWorkout = {
                                    navController.navigate(WearNavRoutes.OPENGYM_ACTIVE_SET)
                                },
                            )
                        }

                        // S4 — Active Exercise & Set Logger
                        composable(WearNavRoutes.OPENGYM_ACTIVE_SET) {
                            ActiveSetLoggerScreen(
                                repository = repository,
                                onOpenRestTimer = {
                                    navController.navigate(WearNavRoutes.OPENGYM_REST_TIMER)
                                },
                                onOpenControls = {
                                    navController.navigate(WearNavRoutes.OPENGYM_SESSION_CONTROLS)
                                },
                                onNoActiveWorkout = {
                                    navController.navigate(WearNavRoutes.OPENGYM_PICKER) {
                                        popUpTo(WearNavRoutes.HUB)
                                    }
                                },
                            )
                        }

                        // S5 — Rest Timer
                        composable(WearNavRoutes.OPENGYM_REST_TIMER) {
                            RestTimerScreen(
                                repository = repository,
                                onRestFinished = {
                                    if (!navController.popBackStack()) {
                                        navController.navigate(WearNavRoutes.OPENGYM_ACTIVE_SET) {
                                            popUpTo(WearNavRoutes.HUB)
                                        }
                                    }
                                },
                            )
                        }

                        // S6 — Workout Session Controls & Summary
                        composable(WearNavRoutes.OPENGYM_SESSION_CONTROLS) {
                            WorkoutControlsSummaryScreen(
                                repository = repository,
                                onDone = {
                                    navController.popBackStack(WearNavRoutes.HUB, inclusive = false)
                                },
                            )
                        }

                        // S7 — Coffee Picker & Spinner
                        composable(WearNavRoutes.COFFEE_PICKER) {
                            CoffeePickerScreen(
                                repository = repository,
                                onOpenYield = { navController.navigate(WearNavRoutes.COFFEE_YIELD) },
                                onStartBrew = { navController.navigate(WearNavRoutes.COFFEE_BREW) },
                            )
                        }

                        // S8 — Coffee Yield & Ratio Preview
                        composable(WearNavRoutes.COFFEE_YIELD) {
                            CoffeeYieldPreviewScreen(
                                repository = repository,
                                onStartBrew = { navController.navigate(WearNavRoutes.COFFEE_BREW) },
                            )
                        }

                        // S9 — Coffee Brew Step & Timer
                        composable(WearNavRoutes.COFFEE_BREW) {
                            CoffeeBrewStepScreen(
                                repository = repository,
                                onBrewDone = {
                                    navController.popBackStack(WearNavRoutes.COFFEE_PICKER, inclusive = false)
                                },
                            )
                        }

                        // S10 — Daily Calorie & Macro Ring
                        composable(WearNavRoutes.FOOD_RING) {
                            FoodDailyRingScreen(
                                repository = repository,
                                onQuickLog = { navController.navigate(WearNavRoutes.FOOD_QUICK_LOG) },
                            )
                        }

                        // S11 — Food Quick-Log Picker
                        composable(WearNavRoutes.FOOD_QUICK_LOG) {
                            FoodQuickLogScreen(
                                repository = repository,
                                onSelectFood = { foodId ->
                                    navController.navigate(WearNavRoutes.foodPortionRoute(foodId))
                                },
                                onBack = { navController.popBackStack() },
                            )
                        }

                        // S12 — Serving Portion Confirmation
                        composable(WearNavRoutes.FOOD_PORTION) { backStackEntry ->
                            val foodId = backStackEntry.arguments?.getString("foodId").orEmpty()
                            FoodPortionConfirmScreen(
                                repository = repository,
                                foodId = foodId,
                                onDone = {
                                    navController.popBackStack(WearNavRoutes.FOOD_RING, inclusive = false)
                                },
                            )
                        }
                    }
                }
            }
        }
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val route = extractValidStartRoute(intent)
        if (route != null) {
            pendingDeepLinkRoute.value = route
        }
    }

    private fun extractValidStartRoute(intent: Intent?): String? {
        val raw = intent?.getStringExtra(WearSurfaceRefresher.EXTRA_START_ROUTE)?.trim()
        if (raw.isNullOrEmpty()) return null
        return when (raw) {
            WearNavRoutes.HUB,
            WearNavRoutes.SHOPPING_LIST,
            WearNavRoutes.SHOPPING_ADD_QTY,
            WearNavRoutes.OPENGYM_PICKER,
            WearNavRoutes.OPENGYM_ACTIVE_SET,
            WearNavRoutes.OPENGYM_REST_TIMER,
            WearNavRoutes.OPENGYM_SESSION_CONTROLS,
            WearNavRoutes.COFFEE_PICKER,
            WearNavRoutes.COFFEE_YIELD,
            WearNavRoutes.COFFEE_BREW,
            WearNavRoutes.FOOD_RING,
            WearNavRoutes.FOOD_QUICK_LOG,
            -> raw

            else -> null
        }
    }
}
