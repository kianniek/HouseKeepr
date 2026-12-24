package com.kianhamidi.housekeepr.wear.surfaces

import android.app.PendingIntent
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import androidx.wear.protolayout.ActionBuilders
import androidx.wear.tiles.TileService
import androidx.wear.watchface.complications.datasource.ComplicationDataSourceUpdateRequester
import com.google.common.util.concurrent.ListenableFuture
import com.kianhamidi.housekeepr.wear.complications.CoffeeComplicationService
import com.kianhamidi.housekeepr.wear.complications.FoodCaloriesComplicationService
import com.kianhamidi.housekeepr.wear.complications.OpenGymComplicationService
import com.kianhamidi.housekeepr.wear.complications.ShoppingComplicationService
import com.kianhamidi.housekeepr.wear.data.WearRepository
import com.kianhamidi.housekeepr.wear.presentation.MainActivity
import com.kianhamidi.housekeepr.wear.tiles.CoffeePickerTileService
import com.kianhamidi.housekeepr.wear.tiles.FoodTrackerTileService
import com.kianhamidi.housekeepr.wear.tiles.OpenGymTileService
import com.kianhamidi.housekeepr.wear.tiles.ShoppingListTileService
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.launch
import java.util.concurrent.CompletableFuture
import java.util.concurrent.Executor
import java.util.concurrent.Future

/**
 * Central coordinator for refreshing Wear OS Tiles (`T1`–`T4`) and Watch Face
 * Complications (`C1`–`C4`) whenever local or phone-synced state changes, plus
 * shared deep-link helpers into [MainActivity].
 */
object WearSurfaceRefresher {

    /** Intent extra key read by [MainActivity] to open a specific Wear route (`S0`–`S12`). */
    const val EXTRA_START_ROUTE = "wear_start_route"

    fun registerWithRepository(context: Context) {
        val appContext = context.applicationContext
        val repository = WearRepository.getInstance(appContext)
        repository.onSurfaceRefreshRequested = { module ->
            refreshModule(appContext, module)
        }
    }

    fun refresh(context: Context, module: String) = refreshModule(context, module)

    fun refreshModule(context: Context, module: String) {
        val appContext = context.applicationContext
        when (module.lowercase()) {
            "shopping" -> refreshShopping(appContext)
            "opengym" -> refreshOpenGym(appContext)
            "coffee" -> refreshCoffee(appContext)
            "food" -> refreshFood(appContext)
            else -> refreshAll(appContext)
        }
    }

    fun refreshShopping(context: Context) {
        requestTileUpdate(context, ShoppingListTileService::class.java)
        requestComplicationUpdate(context, ShoppingComplicationService::class.java)
    }

    fun refreshOpenGym(context: Context) {
        requestTileUpdate(context, OpenGymTileService::class.java)
        requestComplicationUpdate(context, OpenGymComplicationService::class.java)
    }

    fun refreshCoffee(context: Context) {
        requestTileUpdate(context, CoffeePickerTileService::class.java)
        requestComplicationUpdate(context, CoffeeComplicationService::class.java)
    }

    fun refreshFood(context: Context) {
        requestTileUpdate(context, FoodTrackerTileService::class.java)
        requestComplicationUpdate(context, FoodCaloriesComplicationService::class.java)
    }

    fun refreshAll(context: Context) {
        refreshShopping(context)
        refreshOpenGym(context)
        refreshCoffee(context)
        refreshFood(context)
    }

    fun launchRoutePendingIntent(
        context: Context,
        route: String,
        requestCode: Int,
    ): PendingIntent {
        val intent = Intent(context, MainActivity::class.java).apply {
            action = "com.kianhamidi.housekeepr.wear.OPEN_ROUTE.$route"
            putExtra(EXTRA_START_ROUTE, route)
            flags = Intent.FLAG_ACTIVITY_NEW_TASK or
                Intent.FLAG_ACTIVITY_CLEAR_TOP or
                Intent.FLAG_ACTIVITY_SINGLE_TOP
        }
        return PendingIntent.getActivity(
            context,
            requestCode,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    fun launchRouteAction(
        context: Context,
        route: String,
    ): ActionBuilders.LaunchAction {
        val activity = ActionBuilders.AndroidActivity.Builder()
            .setPackageName(context.packageName)
            .setClassName(MainActivity::class.java.name)
            .addKeyToExtraMapping(
                EXTRA_START_ROUTE,
                ActionBuilders.AndroidStringExtra.Builder()
                    .setValue(route)
                    .build(),
            )
            .build()
        return ActionBuilders.LaunchAction.Builder()
            .setAndroidActivity(activity)
            .build()
    }

    internal fun <T> immediateFuture(value: T): ListenableFuture<T> =
        CompletableListenableFuture(CompletableFuture.completedFuture(value))

    internal fun <T> suspendToFuture(
        scope: CoroutineScope,
        block: suspend () -> T,
    ): ListenableFuture<T> {
        val cf = CompletableFuture<T>()
        scope.launch {
            try {
                cf.complete(block())
            } catch (t: Throwable) {
                cf.completeExceptionally(t)
            }
        }
        return CompletableListenableFuture(cf)
    }

    private fun requestTileUpdate(context: Context, tileClass: Class<out TileService>) {
        runCatching {
            TileService.getUpdater(context).requestUpdate(tileClass)
        }
    }

    private fun requestComplicationUpdate(context: Context, serviceClass: Class<*>) {
        runCatching {
            ComplicationDataSourceUpdateRequester
                .create(context, ComponentName(context, serviceClass))
                .requestUpdateAll()
        }
    }

    private class CompletableListenableFuture<T>(
        private val delegate: CompletableFuture<T>,
    ) : ListenableFuture<T>, Future<T> by delegate {
        override fun addListener(listener: Runnable, executor: Executor) {
            delegate.whenComplete { _, _ -> executor.execute(listener) }
        }
    }
}
