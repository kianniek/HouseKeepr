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
 * `C2` — OpenGym Active Sets / Rest Countdown Complication (`SHORT_TEXT` & `RANGED_VALUE`).
 * Opens `S5` when resting, `S4` when an active workout is running, or `S3` when idle.
 */
class OpenGymComplicationService : SuspendingComplicationDataSourceService() {

    override fun getPreviewData(type: ComplicationType): ComplicationData? {
        val moduleName = getString(R.string.opengym_module_name)
        return when (type) {
            ComplicationType.SHORT_TEXT -> buildShortText(
                text = "7/15",
                title = "Sets",
                description = "$moduleName 7 of 15 sets completed",
                route = null,
            )

            ComplicationType.RANGED_VALUE -> buildRanged(
                value = 7f,
                min = 0f,
                max = 15f,
                text = "7/15",
                title = "Sets",
                description = "$moduleName 7 of 15 sets completed",
                route = null,
            )

            else -> null
        }
    }

    override suspend fun onComplicationRequest(request: ComplicationRequest): ComplicationData? {
        val moduleName = getString(R.string.opengym_module_name)
        val state = WearLocalStore(applicationContext).loadOpenGym()
        val active = state.activeWorkout
        val now = System.currentTimeMillis()

        val text: String
        val title: String
        val description: String
        val route: String
        val value: Float
        val max: Float

        if (active != null && active.isResting(now)) {
            val remaining = active.remainingRestSeconds(now)
            val total = active.restTotalSeconds.coerceAtLeast(1)
            text = formatSeconds(remaining)
            title = "Rest"
            description = "$moduleName rest timer $text remaining"
            route = WearNavRoutes.OPENGYM_REST_TIMER
            value = remaining.toFloat().coerceIn(0f, total.toFloat())
            max = total.toFloat()
        } else if (active != null) {
            val totalSets = active.totalSetsCount.coerceAtLeast(1)
            val completed = active.completedSetsCount.coerceIn(0, totalSets)
            text = "$completed/$totalSets"
            title = "Sets"
            description = "${active.workoutName}: $completed of $totalSets sets"
            route = WearNavRoutes.OPENGYM_ACTIVE_SET
            value = completed.toFloat()
            max = totalSets.toFloat()
        } else {
            text = "Ready"
            title = "Gym"
            description = "$moduleName ready to start workout"
            route = WearNavRoutes.OPENGYM_PICKER
            value = 0f
            max = 1f
        }

        return when (request.complicationType) {
            ComplicationType.SHORT_TEXT -> buildShortText(text, title, description, route)
            ComplicationType.RANGED_VALUE -> buildRanged(value, 0f, max, text, title, description, route)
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
            Icon.createWithResource(applicationContext, R.drawable.ic_wear_opengym),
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
                            requestCode = 1002,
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
            Icon.createWithResource(applicationContext, R.drawable.ic_wear_opengym),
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
                            requestCode = 1002,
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
