package com.kianhamidi.housekeepr.wear.complications

import android.graphics.drawable.Icon
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationType
import androidx.wear.watchface.complications.data.GoalProgressComplicationData
import androidx.wear.watchface.complications.data.MonochromaticImage
import androidx.wear.watchface.complications.data.PlainComplicationText
import androidx.wear.watchface.complications.data.ShortTextComplicationData
import androidx.wear.watchface.complications.datasource.ComplicationRequest
import androidx.wear.watchface.complications.datasource.SuspendingComplicationDataSourceService
import com.kianhamidi.housekeepr.wear.R
import com.kianhamidi.housekeepr.wear.data.WearLocalStore
import com.kianhamidi.housekeepr.wear.presentation.WearNavRoutes
import com.kianhamidi.housekeepr.wear.surfaces.WearSurfaceRefresher

/**
 * `C4` — Daily Calories Complication (`GOAL_PROGRESS` & `SHORT_TEXT`).
 * Supports >100% progress via [GoalProgressComplicationData] and opens `S10` on tap.
 */
class FoodCaloriesComplicationService : SuspendingComplicationDataSourceService() {

    override fun getPreviewData(type: ComplicationType): ComplicationData? = when (type) {
        ComplicationType.GOAL_PROGRESS -> buildGoalProgress(
            consumedKcal = 1420,
            goalKcal = 2000,
            withTapAction = false,
        )

        ComplicationType.SHORT_TEXT -> buildShortText(
            consumedKcal = 1420,
            goalKcal = 2000,
            withTapAction = false,
        )

        else -> null
    }

    override suspend fun onComplicationRequest(request: ComplicationRequest): ComplicationData? {
        val state = WearLocalStore(applicationContext).loadFood()
        val consumed = state.totalKcal.coerceAtLeast(0)
        val goal = state.dailyKcalGoal.coerceAtLeast(1)

        return when (request.complicationType) {
            ComplicationType.GOAL_PROGRESS -> buildGoalProgress(consumed, goal, withTapAction = true)
            ComplicationType.SHORT_TEXT -> buildShortText(consumed, goal, withTapAction = true)
            else -> null
        }
    }

    private fun buildGoalProgress(
        consumedKcal: Int,
        goalKcal: Int,
        withTapAction: Boolean,
    ): GoalProgressComplicationData {
        val icon = MonochromaticImage.Builder(
            Icon.createWithResource(applicationContext, R.drawable.ic_wear_food),
        ).build()

        return GoalProgressComplicationData.Builder(
            value = consumedKcal.toFloat(),
            targetValue = goalKcal.toFloat(),
            contentDescription = PlainComplicationText.Builder(
                "$consumedKcal of $goalKcal kilocalories",
            ).build(),
        )
            .setText(PlainComplicationText.Builder(consumedKcal.toString()).build())
            .setTitle(PlainComplicationText.Builder("kcal").build())
            .setMonochromaticImage(icon)
            .apply {
                if (withTapAction) {
                    setTapAction(
                        WearSurfaceRefresher.launchRoutePendingIntent(
                            context = applicationContext,
                            route = WearNavRoutes.FOOD_RING,
                            requestCode = 1004,
                        ),
                    )
                }
            }
            .build()
    }

    private fun buildShortText(
        consumedKcal: Int,
        goalKcal: Int,
        withTapAction: Boolean,
    ): ShortTextComplicationData {
        val icon = MonochromaticImage.Builder(
            Icon.createWithResource(applicationContext, R.drawable.ic_wear_food),
        ).build()

        return ShortTextComplicationData.Builder(
            text = PlainComplicationText.Builder(consumedKcal.toString()).build(),
            contentDescription = PlainComplicationText.Builder(
                "$consumedKcal of $goalKcal kilocalories",
            ).build(),
        )
            .setTitle(PlainComplicationText.Builder("kcal").build())
            .setMonochromaticImage(icon)
            .apply {
                if (withTapAction) {
                    setTapAction(
                        WearSurfaceRefresher.launchRoutePendingIntent(
                            context = applicationContext,
                            route = WearNavRoutes.FOOD_RING,
                            requestCode = 1004,
                        ),
                    )
                }
            }
            .build()
    }
}
