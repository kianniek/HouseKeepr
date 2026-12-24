package com.kianhamidi.housekeepr.wear.tiles

import androidx.wear.protolayout.ColorBuilders
import androidx.wear.protolayout.DimensionBuilders
import androidx.wear.protolayout.DimensionBuilders.dp
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.DimensionBuilders.wrap
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.protolayout.ModifiersBuilders
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders
import androidx.wear.protolayout.material3.ButtonColors
import androidx.wear.protolayout.material3.MaterialScope
import androidx.wear.protolayout.material3.Typography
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
import com.kianhamidi.housekeepr.wear.data.WearGroceryItem
import com.kianhamidi.housekeepr.wear.data.WearLocalStore
import com.kianhamidi.housekeepr.wear.data.WearShoppingState
import com.kianhamidi.housekeepr.wear.presentation.WearNavRoutes
import com.kianhamidi.housekeepr.wear.surfaces.WearSurfaceRefresher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel

/**
 * `T1` — Shopping List ProtoLayout Material 3 Tile.
 * Non-scrolling summary showing remaining count, top 3 unchecked items, and
 * an edge button launching `S1`.
 */
class ShoppingListTileService : TileService() {

    private val serviceScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    override fun onTileRequest(
        requestParams: RequestBuilders.TileRequest,
    ): ListenableFuture<TileBuilders.Tile> = WearSurfaceRefresher.suspendToFuture(serviceScope) {
        val state = WearLocalStore(applicationContext).loadShopping()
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
        state: WearShoppingState,
    ): LayoutElementBuilders.LayoutElement {
        val openListAction = WearSurfaceRefresher.launchRouteAction(
            context = applicationContext,
            route = WearNavRoutes.SHOPPING_LIST,
        )
        val remaining = state.uncheckedCount
        val titleText = if (remaining > 0) "Shopping · $remaining left" else "Shopping · All done"
        val previewItems = state.uncheckedItems.take(3)

        return materialScope(
            context = applicationContext,
            deviceConfiguration = requestParams.deviceConfiguration,
            allowDynamicTheme = true,
        ) {
            primaryLayout(
                titleSlot = {
                    text(
                        text = titleText.layoutString,
                        typography = Typography.TITLE_SMALL,
                        color = TEAL_ACCENT.argb,
                        maxLines = 1,
                    )
                },
                mainSlot = {
                    if (previewItems.isEmpty()) {
                        text(
                            text = "List clear ✓".layoutString,
                            typography = Typography.BODY_MEDIUM,
                            color = ON_SURFACE_VARIANT.argb,
                            maxLines = 1,
                        )
                    } else {
                        buildItemRows(previewItems)
                    }
                },
                bottomSlot = {
                    textEdgeButton(
                        onClick = clickable(action = openListAction),
                        colors = ButtonColors(
                            containerColor = TEAL_CONTAINER.argb,
                            labelColor = TEAL_ON_CONTAINER.argb,
                        ),
                        labelContent = {
                            text(text = "Open list".layoutString)
                        },
                    )
                },
            )
        }
    }

    private fun MaterialScope.buildItemRows(
        items: List<WearGroceryItem>,
    ): LayoutElementBuilders.LayoutElement {
        val column = LayoutElementBuilders.Column.Builder()
            .setWidth(expand())
            .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)

        items.forEachIndexed { index, item ->
            if (index > 0) {
                column.addContent(
                    LayoutElementBuilders.Spacer.Builder()
                        .setHeight(dp(4f))
                        .build(),
                )
            }
            val dot = LayoutElementBuilders.Box.Builder()
                .setWidth(dp(6f))
                .setHeight(dp(6f))
                .setModifiers(
                    ModifiersBuilders.Modifiers.Builder()
                        .setBackground(
                            ModifiersBuilders.Background.Builder()
                                .setColor(ColorBuilders.argb(TEAL_ACCENT))
                                .setCorner(
                                    ModifiersBuilders.Corner.Builder()
                                        .setRadius(dp(3f))
                                        .build(),
                                )
                                .build(),
                        )
                        .build(),
                )
                .build()

            val row = LayoutElementBuilders.Row.Builder()
                .setWidth(expand())
                .setHeight(wrap())
                .setVerticalAlignment(LayoutElementBuilders.VERTICAL_ALIGN_CENTER)
                .setModifiers(
                    ModifiersBuilders.Modifiers.Builder()
                        .setBackground(
                            ModifiersBuilders.Background.Builder()
                                .setColor(ColorBuilders.argb(SURFACE_CONTAINER))
                                .setCorner(
                                    ModifiersBuilders.Corner.Builder()
                                        .setRadius(dp(12f))
                                        .build(),
                                )
                                .build(),
                        )
                        .setPadding(
                            ModifiersBuilders.Padding.Builder()
                                .setStart(dp(8f))
                                .setEnd(dp(8f))
                                .setTop(dp(4f))
                                .setBottom(dp(4f))
                                .build(),
                        )
                        .build(),
                )
                .addContent(dot)
                .addContent(
                    LayoutElementBuilders.Spacer.Builder()
                        .setWidth(dp(6f))
                        .build(),
                )
                .addContent(
                    LayoutElementBuilders.Box.Builder()
                        .setWidth(DimensionBuilders.weight(1f))
                        .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_START)
                        .addContent(
                            text(
                                text = item.name.layoutString,
                                typography = Typography.BODY_SMALL,
                                color = ON_SURFACE.argb,
                                maxLines = 1,
                            ),
                        )
                        .build(),
                )
                .addContent(
                    LayoutElementBuilders.Spacer.Builder()
                        .setWidth(dp(4f))
                        .build(),
                )
                .addContent(
                    text(
                        text = item.quantityLabel().layoutString,
                        typography = Typography.LABEL_SMALL,
                        color = ON_SURFACE_VARIANT.argb,
                        maxLines = 1,
                    ),
                )
                .build()

            column.addContent(row)
        }

        return column.build()
    }

    private companion object {
        const val RESOURCES_VERSION = "1"
        const val FRESHNESS_INTERVAL_MS = 15 * 60 * 1000L

        const val SURFACE_CONTAINER = 0xFF1B1B1F.toInt()
        const val ON_SURFACE = 0xFFF4F4F6.toInt()
        const val ON_SURFACE_VARIANT = 0xFFC7C6CA.toInt()
        const val TEAL_ACCENT = 0xFF80CBC4.toInt()
        const val TEAL_CONTAINER = 0xFF004D40.toInt()
        const val TEAL_ON_CONTAINER = 0xFFA7F3EC.toInt()
    }
}
