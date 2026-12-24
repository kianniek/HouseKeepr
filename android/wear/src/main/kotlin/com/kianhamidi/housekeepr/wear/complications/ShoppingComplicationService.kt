package com.kianhamidi.housekeepr.wear.complications

import android.graphics.drawable.Icon
import androidx.wear.watchface.complications.data.ComplicationData
import androidx.wear.watchface.complications.data.ComplicationType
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
 * `C1` — Shopping List Remaining Count Complication (`SHORT_TEXT`).
 * Displays remaining unchecked grocery count and opens `S1` on tap.
 */
class ShoppingComplicationService : SuspendingComplicationDataSourceService() {

    override fun getPreviewData(type: ComplicationType): ComplicationData? {
        if (type != ComplicationType.SHORT_TEXT) return null
        return buildShortText(remainingCount = 6, withTapAction = false)
    }

    override suspend fun onComplicationRequest(request: ComplicationRequest): ComplicationData? {
        if (request.complicationType != ComplicationType.SHORT_TEXT) return null
        val state = WearLocalStore(applicationContext).loadShopping()
        return buildShortText(remainingCount = state.uncheckedCount, withTapAction = true)
    }

    private fun buildShortText(remainingCount: Int, withTapAction: Boolean): ShortTextComplicationData {
        val text = if (remainingCount <= 0) "0" else remainingCount.toString()
        val description = if (remainingCount == 1) {
            "1 shopping item left"
        } else {
            "$remainingCount shopping items left"
        }
        val icon = MonochromaticImage.Builder(
            Icon.createWithResource(applicationContext, R.drawable.ic_wear_shopping),
        ).build()

        return ShortTextComplicationData.Builder(
            text = PlainComplicationText.Builder(text).build(),
            contentDescription = PlainComplicationText.Builder(description).build(),
        )
            .setTitle(PlainComplicationText.Builder("Shop").build())
            .setMonochromaticImage(icon)
            .apply {
                if (withTapAction) {
                    setTapAction(
                        WearSurfaceRefresher.launchRoutePendingIntent(
                            context = applicationContext,
                            route = WearNavRoutes.SHOPPING_LIST,
                            requestCode = 1001,
                        ),
                    )
                }
            }
            .build()
    }
}
