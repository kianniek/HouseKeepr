package com.kianhamidi.housekeepr.wear.complications

import android.graphics.drawable.Icon
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.MonochromaticImage
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.RangedValueComplicationData
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import androidx.wear.watchface.complications.datasource.SuspendingComplicationDataSourceService
import com.kianhamidi.housekeepr.wear.R
import com.kianhamidi.housekeepr.wear.data.WearLocalStore
import com.kianhamidi.housekeepr.wear.presentation.WearNavRoutes
import com.kianhamidi.housekeepr.wear.surfaces.WearSurfaceRefresher
import java.util.Locale

/**
 * `C3` — Coffee Brew Timer / Selected Recipe Complication (`SHORT_TEXT` & `RANGED_VALUE`).
 * Opens `S9` when a brew step/timer is active, or `S7` when idle.
 */
class CoffeeComplicationService : SuspendingComplicationDataSourceService() {

    override fun getPreviewData(type: ComplicationType): ComplicationData? = when (type) {
        ComplicationType.SHORT_TEXT -> buildShortText(
            text = "Latte",
            title = "240ml",
            description = "Coffee Picker: Latte 240 ml",
            route = null,
        )

        ComplicationType.RANGED_VALUE -> buildRanged(
            value = 28f,
            min = 0f,
            max = 45f,
            text = "0:28",
            title = "Brew",
            description = "Coffee brew timer 28 seconds left",
            route = null,
        )

        else -> null
    }

    override suspend fun onComplicationRequest(request: ComplicationRequest): ComplicationData? {
        val state = WearLocalStore(applicationContext).loadCoffee()
        val recipe = state.selectedRecipe
        val now = System.currentTimeMillis()
        val timerEnds = state.activeTimerEndsAtMs
        val hasActiveTimer = timerEnds != null && timerEnds > now

        val text: String
        val title: String
        val description: String
        val route: String
        val value: Float
        val min: Float
        val max: Float

        if (hasActiveTimer) {
            val remaining = ((timerEnds!! - now).coerceAtLeast(0L) / 1000L).toInt()
            val total = (state.activeTimerTotalSeconds ?: remaining.coerceAtLeast(1)).coerceAtLeast(1)
            text = formatSeconds(remaining)
            title = "Brew"
            description = "${recipe.displayName} brew timer $text left"
            route = WearNavRoutes.COFFEE_BREW
            value = remaining.toFloat().coerceIn(0f, total.toFloat())
            min = 0f
            max = total.toFloat()
        } else if (state.activeStepIndex > 0 && recipe.brewSteps.isNotEmpty()) {
            val stepNum = (state.activeStepIndex + 1).coerceAtMost(recipe.brewSteps.size)
            val totalSteps = recipe.brewSteps.size
            text = "$stepNum/$totalSteps"
            title = "Brew"
            description = "${recipe.displayName} step $stepNum of $totalSteps"
            route = WearNavRoutes.COFFEE_BREW
            value = stepNum.toFloat()
            min = 0f
            max = totalSteps.toFloat()
        } else {
            text = recipe.displayName.take(7)
            title = "${state.selectedYieldMl}ml"
            description = "Coffee Picker: ${recipe.displayName} ${state.selectedYieldMl} ml"
            route = WearNavRoutes.COFFEE_PICKER
            value = state.selectedYieldMl.toFloat().coerceIn(30f, 480f)
            min = 30f
            max = 480f
        }

        return when (request.complicationType) {
            ComplicationType.SHORT_TEXT -> buildShortText(text, title, description, route)
            ComplicationType.RANGED_VALUE -> buildRanged(value, min, max, text, title, description, route)
            else -> null
        }
    }

    private fun buildShortText(
        text: String,
        title: String,
        description: String,
        route: String?,
    ): ShortTextComplicationData {
        val icon = MonochromaticImage.Builder(
            Icon.createWithResource(applicationContext, R.drawable.ic_wear_coffee),
        ).build()

        return ShortTextComplicationData.Builder(
            text = PlainComplicationText.Builder(text).build(),
            contentDescription = PlainComplicationText.Builder(description).build(),
        )
            .setTitle(PlainComplicationText.Builder(title).build())
            .setMonochromaticImage(icon)
            .apply {
                if (route != null) {
                    setTapAction(
                        WearSurfaceRefresher.launchRoutePendingIntent(
                            context = applicationContext,
                            route = route,
                            requestCode = 1003,
                        ),
                    )
                }
            }
            .build()
    }

    private fun buildRanged(
        value: Float,
        min: Float,
        max: Float,
        text: String,
        title: String,
        description: String,
        route: String?,
    ): RangedValueComplicationData {
        val icon = MonochromaticImage.Builder(
            Icon.createWithResource(applicationContext, R.drawable.ic_wear_coffee),
        ).build()

        return RangedValueComplicationData.Builder(
            value = value.coerceIn(min, max),
            min = min,
            max = max,
            contentDescription = PlainComplicationText.Builder(description).build(),
        )
            .setText(PlainComplicationText.Builder(text).build())
            .setTitle(PlainComplicationText.Builder(title).build())
            .setMonochromaticImage(icon)
            .apply {
                if (route != null) {
                    setTapAction(
                        WearSurfaceRefresher.launchRoutePendingIntent(
                            context = applicationContext,
                            route = route,
                            requestCode = 1003,
                        ),
                    )
                }
            }
            .build()
    }

    private fun formatSeconds(seconds: Int): String {
        val safe = seconds.coerceAtLeast(0)
        val mins = safe / 60
        val secs = safe % 60
        return String.format(Locale.US, "%d:%02d", mins, secs)
    }
}
