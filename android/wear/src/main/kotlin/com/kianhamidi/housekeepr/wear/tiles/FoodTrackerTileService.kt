package com.kianhamidi.housekeepr.wear.tiles

import androidx.wear.protolayout.DimensionBuilders.dp
import com.kianhamidi.housekeepr.wear.R
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders
import androidx.wear.protolayout.material3.ButtonColors
import androidx.wear.protolayout.material3.ProgressIndicatorColors
import androidx.wear.protolayout.material3.Typography
import androidx.wear.protolayout.material3.circularProgressIndicator
import androidx.wear.protolayout.material3.materialScope
import androidx.wear.protolayout.material3.primaryLayout
import androidx.wear.protolayout.material3.text
import androidx.wear.protolayout.material3.textEdgeButton
import androidx.wear.protolayout.modifiers.clickable
import androidx.wear.protolayout.types.argb
import androidx.wear.protolayout.types.layoutString
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders
import androidx.wear.tiles.TileService
import com.google.common.util.concurrent.ListenableFuture
import com.kianhamidi.housekeepr.wear.data.WearFoodState
import com.kianhamidi.housekeepr.wear.data.WearLocalStore
import com.kianhamidi.housekeepr.wear.presentation.WearNavRoutes
import com.kianhamidi.housekeepr.wear.surfaces.WearSurfaceRefresher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import java.text.NumberFormat
import java.util.Locale

/**
 * `T4` — Food Tracker ProtoLayout Material 3 Tile.
 * Renders an outer bezel `circularProgressIndicator` (Emerald / Coral when over target),
 * remaining kcal, consumed / goal kcal, compact `P · C · F` summary, and
 * `textEdgeButton("+ Quick Log")` launching `S11`.
 */
class FoodTrackerTileService : TileService() {

    private val serviceScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    override fun onTileRequest(
        requestParams: RequestBuilders.TileRequest,
    ): ListenableFuture<TileBuilders.Tile> = WearSurfaceRefresher.suspendToFuture(serviceScope) {
        val state = WearLocalStore(applicationContext).loadFood()
        val rootLayout = buildTileLayout(requestParams, state)

        TileBuilders.Tile.Builder()
            .setResourcesVersion(RESOURCES_VERSION)
            .setFreshnessIntervalMillis(FRESHNESS_INTERVAL_MS)
            .setTileTimeline(
                TimelineBuilders.Timeline.fromLayoutElement(rootLayout),
            )
            .build()
    }

    override fun onTileResourcesRequest(
        requestParams: RequestBuilders.ResourcesRequest,
    ): ListenableFuture<ResourceBuilders.Resources> = WearSurfaceRefresher.immediateFuture(
        ResourceBuilders.Resources.Builder()
            .setVersion(RESOURCES_VERSION)
            .build(),
    )

    override fun onDestroy() {
        super.onDestroy()
        serviceScope.cancel()
    }

    private fun buildTileLayout(
        requestParams: RequestBuilders.TileRequest,
        state: WearFoodState,
    ): LayoutElementBuilders.LayoutElement {
        val formatter = NumberFormat.getIntegerInstance(Locale.US)
        val isOver = state.isOverTarget
        val accentColor = if (isOver) CORAL_OVER else EMERALD_PRIMARY
        val headline = if (isOver) {
            "+${formatter.format(-state.remainingKcal)} over"
        } else {
            "${formatter.format(state.remainingKcal)} left"
        }
        val ratioLine = "${formatter.format(state.totalKcal)} / ${formatter.format(state.dailyKcalGoal)} kcal"
        val macrosLine = "P ${state.totalProteinGrams}g · C ${state.totalCarbsGrams}g · F ${state.totalFatGrams}g"

        val quickLogAction = WearSurfaceRefresher.launchRouteAction(
            context = applicationContext,
            route = WearNavRoutes.FOOD_QUICK_LOG,
        )

        return materialScope(
            context = applicationContext,
            deviceConfiguration = requestParams.deviceConfiguration,
            allowDynamicTheme = true,
        ) {
            LayoutElementBuilders.Box.Builder()
                .setWidth(expand())
                .setHeight(expand())
                .addContent(
                    circularProgressIndicator(
                        staticProgress = state.goalProgress.coerceIn(0f, 1f),
                        colors = ProgressIndicatorColors(
                            indicatorColor = accentColor.argb,
                            trackColor = TRACK_COLOR.argb,
                        ),
                    ),
                )
                .addContent(
                    primaryLayout(
                        titleSlot = {
                            text(
                                text = getString(R.string.food_tracker_module_name).layoutString,
                                typography = Typography.TITLE_SMALL,
                                color = accentColor.argb,
                                maxLines = 1,
                            )
                        },
                        mainSlot = {
                            LayoutElementBuilders.Column.Builder()
                                .setWidth(expand())
                                .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
                                .addContent(
                                    text(
                                        text = headline.layoutString,
                                        typography = Typography.NUMERAL_SMALL,
                                        color = if (isOver) CORAL_OVER.argb else ON_SURFACE.argb,
                                        maxLines = 1,
                                    ),
                                )
                                .addContent(
                                    LayoutElementBuilders.Spacer.Builder()
                                        .setHeight(dp(2f))
                                        .build(),
                                )
                                .addContent(
                                    text(
                                        text = ratioLine.layoutString,
                                        typography = Typography.BODY_SMALL,
                                        color = ON_SURFACE_VARIANT.argb,
                                        maxLines = 1,
                                    ),
                                )
                                .addContent(
                                    LayoutElementBuilders.Spacer.Builder()
                                        .setHeight(dp(2f))
                                        .build(),
                                )
                                .addContent(
                                    text(
                                        text = macrosLine.layoutString,
                                        typography = Typography.LABEL_SMALL,
                                        color = ON_SURFACE_VARIANT.argb,
                                        maxLines = 1,
                                    ),
                                )
                                .build()
                        },
                        bottomSlot = {
                            textEdgeButton(
                                onClick = clickable(action = quickLogAction),
                                colors = ButtonColors(
                                    containerColor = EMERALD_CONTAINER.argb,
                                    labelColor = EMERALD_PRIMARY.argb,
                                ),
                                labelContent = {
                                    text(text = "+ Quick Log".layoutString)
                                },
                            )
                        },
                    ),
                )
                .build()
        }
    }

    private companion object {
        const val RESOURCES_VERSION = "1"
        const val FRESHNESS_INTERVAL_MS = 15 * 60 * 1000L

        const val ON_SURFACE = 0xFFF4F4F6.toInt()
        const val ON_SURFACE_VARIANT = 0xFFC7C6CA.toInt()
        const val TRACK_COLOR = 0xFF25262B.toInt()
        const val EMERALD_PRIMARY = 0xFF6EE7B7.toInt()
        const val EMERALD_CONTAINER = 0xFF064E3B.toInt()
        const val CORAL_OVER = 0xFFFF8A80.toInt()
    }
}
