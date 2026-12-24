package com.kianhamidi.housekeepr.wear.tiles

import androidx.wear.protolayout.ColorBuilders
import androidx.wear.protolayout.DimensionBuilders
import androidx.wear.protolayout.DimensionBuilders.dp
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.protolayout.ModifiersBuilders
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders
import androidx.wear.protolayout.material3.ButtonColors
import androidx.wear.protolayout.material3.Typography
import androidx.wear.protolayout.material3.buttonGroup
import androidx.wear.protolayout.material3.materialScope
import androidx.wear.protolayout.material3.primaryLayout
import androidx.wear.protolayout.material3.text
import androidx.wear.protolayout.material3.textButton
import androidx.wear.protolayout.modifiers.clickable
import androidx.wear.protolayout.types.argb
import androidx.wear.protolayout.types.layoutString
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders
import androidx.wear.tiles.TileService
import com.google.common.util.concurrent.ListenableFuture
import com.kianhamidi.housekeepr.wear.data.WearCoffeeLayer
import com.kianhamidi.housekeepr.wear.data.WearCoffeeState
import com.kianhamidi.housekeepr.wear.data.WearLocalStore
import com.kianhamidi.housekeepr.wear.presentation.WearNavRoutes
import com.kianhamidi.housekeepr.wear.surfaces.WearSurfaceRefresher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel

/**
 * `T3` — Coffee Picker ProtoLayout Material 3 Tile.
 * Displays a proportional color ratio band preview + recipe summary
 * (`Latte · 240 ml · 4 steps`) and `buttonGroup(Spin, Brew)` launching `S7`/`S9`.
 */
class CoffeePickerTileService : TileService() {

    private val serviceScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    override fun onTileRequest(
        requestParams: RequestBuilders.TileRequest,
    ): ListenableFuture<TileBuilders.Tile> = WearSurfaceRefresher.suspendToFuture(serviceScope) {
        val state = WearLocalStore(applicationContext).loadCoffee()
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
        state: WearCoffeeState,
    ): LayoutElementBuilders.LayoutElement {
        val recipe = state.selectedRecipe
        val summary = "${state.selectedYieldMl} ml · ${recipe.brewSteps.size} steps"
        val spinAction = WearSurfaceRefresher.launchRouteAction(
            context = applicationContext,
            route = WearNavRoutes.COFFEE_PICKER,
        )
        val brewAction = WearSurfaceRefresher.launchRouteAction(
            context = applicationContext,
            route = WearNavRoutes.COFFEE_BREW,
        )

        return materialScope(
            context = applicationContext,
            deviceConfiguration = requestParams.deviceConfiguration,
            allowDynamicTheme = true,
        ) {
            primaryLayout(
                titleSlot = {
                    text(
                        text = "Coffee Picker".layoutString,
                        typography = Typography.TITLE_SMALL,
                        color = CREMA_ACCENT.argb,
                        maxLines = 1,
                    )
                },
                mainSlot = {
                    LayoutElementBuilders.Column.Builder()
                        .setWidth(expand())
                        .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
                        .addContent(buildRatioBands(recipe.layers))
                        .addContent(
                            LayoutElementBuilders.Spacer.Builder()
                                .setHeight(dp(8f))
                                .build(),
                        )
                        .addContent(
                            text(
                                text = recipe.displayName.layoutString,
                                typography = Typography.TITLE_MEDIUM,
                                color = ON_SURFACE.argb,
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
                                text = summary.layoutString,
                                typography = Typography.BODY_SMALL,
                                color = ON_SURFACE_VARIANT.argb,
                                maxLines = 1,
                            ),
                        )
                        .build()
                },
                bottomSlot = {
                    buttonGroup {
                        buttonGroupItem {
                            textButton(
                                onClick = clickable(action = spinAction),
                                colors = ButtonColors(
                                    containerColor = BAND_TRACK.argb,
                                    labelColor = ON_SURFACE.argb,
                                ),
                                labelContent = {
                                    text(text = "Spin".layoutString)
                                },
                            )
                        }
                        buttonGroupItem {
                            textButton(
                                onClick = clickable(action = brewAction),
                                colors = ButtonColors(
                                    containerColor = CREMA_ACCENT.argb,
                                    labelColor = ON_CREMA.argb,
                                ),
                                labelContent = {
                                    text(text = "Brew".layoutString)
                                },
                            )
                        }
                    }
                },
            )
        }
    }

    private fun buildRatioBands(layers: List<WearCoffeeLayer>): LayoutElementBuilders.LayoutElement {
        val visibleLayers = layers.ifEmpty {
            listOf(WearCoffeeLayer("espresso", "Espresso", 0xFF3E2723L, 1.0, "1x"))
        }

        val row = LayoutElementBuilders.Row.Builder()
            .setWidth(expand())
            .setHeight(dp(12f))
            .setModifiers(
                ModifiersBuilders.Modifiers.Builder()
                    .setBackground(
                        ModifiersBuilders.Background.Builder()
                            .setColor(ColorBuilders.argb(BAND_TRACK))
                            .setCorner(
                                ModifiersBuilders.Corner.Builder()
                                    .setRadius(dp(6f))
                                    .build(),
                            )
                            .build(),
                    )
                    .setPadding(
                        ModifiersBuilders.Padding.Builder()
                            .setAll(dp(1f))
                            .build(),
                    )
                    .build(),
            )

        visibleLayers.forEachIndexed { index, layer ->
            if (index > 0) {
                row.addContent(
                    LayoutElementBuilders.Spacer.Builder()
                        .setWidth(dp(2f))
                        .build(),
                )
            }
            val weightVal = layer.partsRatio.toFloat().coerceAtLeast(0.2f)
            row.addContent(
                LayoutElementBuilders.Box.Builder()
                    .setWidth(DimensionBuilders.weight(weightVal))
                    .setHeight(expand())
                    .setModifiers(
                        ModifiersBuilders.Modifiers.Builder()
                            .setBackground(
                                ModifiersBuilders.Background.Builder()
                                    .setColor(ColorBuilders.argb(layer.colorArgb.toInt()))
                                    .setCorner(
                                        ModifiersBuilders.Corner.Builder()
                                            .setRadius(dp(4f))
                                            .build(),
                                    )
                                    .build(),
                            )
                            .build(),
                    )
                    .build(),
            )
        }

        return row.build()
    }

    private companion object {
        const val RESOURCES_VERSION = "1"
        const val FRESHNESS_INTERVAL_MS = 30 * 60 * 1000L

        const val ON_SURFACE = 0xFFF4F4F6.toInt()
        const val ON_SURFACE_VARIANT = 0xFFC7C6CA.toInt()
        const val BAND_TRACK = 0xFF25262B.toInt()
        const val CREMA_ACCENT = 0xFFD7B899.toInt()
        const val ON_CREMA = 0xFF2C1B0E.toInt()
    }
}
