package com.kianhamidi.housekeepr.wear.tiles

import androidx.wear.protolayout.ActionBuilders
import androidx.wear.protolayout.DimensionBuilders.dp
import androidx.wear.protolayout.DimensionBuilders.expand
import androidx.wear.protolayout.LayoutElementBuilders
import androidx.wear.protolayout.ResourceBuilders
import androidx.wear.protolayout.TimelineBuilders
import androidx.wear.protolayout.material3.ButtonColors
import androidx.wear.protolayout.material3.ProgressIndicatorColors
import androidx.wear.protolayout.material3.Typography
import androidx.wear.protolayout.material3.buttonGroup
import androidx.wear.protolayout.material3.circularProgressIndicator
import androidx.wear.protolayout.material3.materialScope
import androidx.wear.protolayout.material3.primaryLayout
import androidx.wear.protolayout.material3.text
import androidx.wear.protolayout.material3.textButton
import androidx.wear.protolayout.material3.textEdgeButton
import androidx.wear.protolayout.modifiers.clickable
import androidx.wear.protolayout.types.argb
import androidx.wear.protolayout.types.layoutString
import androidx.wear.tiles.RequestBuilders
import androidx.wear.tiles.TileBuilders
import androidx.wear.tiles.TileService
import com.google.common.util.concurrent.ListenableFuture
import com.kianhamidi.housekeepr.wear.R
import com.kianhamidi.housekeepr.wear.data.WearActiveWorkout
import com.kianhamidi.housekeepr.wear.data.WearLocalStore
import com.kianhamidi.housekeepr.wear.data.WearOpenGymState
import com.kianhamidi.housekeepr.wear.data.WearRepository
import com.kianhamidi.housekeepr.wear.presentation.WearNavRoutes
import com.kianhamidi.housekeepr.wear.surfaces.WearSurfaceRefresher
import kotlinx.coroutines.CoroutineScope
import kotlinx.coroutines.Dispatchers
import kotlinx.coroutines.SupervisorJob
import kotlinx.coroutines.cancel
import java.util.Locale

/**
 * `T2` — OpenGym Adaptive ProtoLayout Material 3 Tile.
 * Adapts between three states:
 * - Idle: favorite workout template + `Start` → `S3`/`S4`
 * - Active: `LIVE` elapsed + current exercise/set + `Open` → `S4`
 * - Resting: outer progress ring + countdown + `Skip` / `Open` → `S5`
 */
class OpenGymTileService : TileService() {

    private val serviceScope = CoroutineScope(SupervisorJob() + Dispatchers.IO)

    override fun onTileRequest(
        requestParams: RequestBuilders.TileRequest,
    ): ListenableFuture<TileBuilders.Tile> = WearSurfaceRefresher.suspendToFuture(serviceScope) {
        if (requestParams.currentState.lastClickableId == ID_SKIP_REST) {
            WearRepository.getInstance(applicationContext).skipRest()
        }

        val state = WearLocalStore(applicationContext).loadOpenGym()
        val now = System.currentTimeMillis()
        val active = state.activeWorkout
        val isResting = active != null && active.isResting(now)

        val rootLayout = when {
            active != null && isResting -> buildRestingLayout(requestParams, active, now)
            active != null -> buildActiveLayout(requestParams, active, now)
            else -> buildIdleLayout(requestParams, state)
        }

        val freshnessMs = when {
            isResting -> 5_000L
            active != null -> 30_000L
            else -> 15 * 60 * 1000L
        }

        TileBuilders.Tile.Builder()
            .setResourcesVersion(RESOURCES_VERSION)
            .setFreshnessIntervalMillis(freshnessMs)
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

    private fun buildIdleLayout(
        requestParams: RequestBuilders.TileRequest,
        state: WearOpenGymState,
    ): LayoutElementBuilders.LayoutElement {
        val favorite = state.templates.firstOrNull { it.isFavorite } ?: state.templates.firstOrNull()
        val title = favorite?.name ?: "Quick Workout"
        val subtitle = if (favorite != null) {
            "${favorite.exerciseCount} exercises · ~${favorite.estimatedMinutes}m"
        } else {
            "Ready to train"
        }
        val startRoute = if (favorite != null) {
            WearNavRoutes.OPENGYM_PICKER
        } else {
            WearNavRoutes.OPENGYM_ACTIVE_SET
        }
        val startAction = WearSurfaceRefresher.launchRouteAction(applicationContext, startRoute)

        return materialScope(
            context = applicationContext,
            deviceConfiguration = requestParams.deviceConfiguration,
            allowDynamicTheme = true,
        ) {
            primaryLayout(
                titleSlot = {
                    text(
                        text = getString(R.string.opengym_module_name).layoutString,
                        typography = Typography.TITLE_SMALL,
                        color = ORANGE_PRIMARY.argb,
                        maxLines = 1,
                    )
                },
                mainSlot = {
                    LayoutElementBuilders.Column.Builder()
                        .setWidth(expand())
                        .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
                        .addContent(
                            text(
                                text = title.layoutString,
                                typography = Typography.TITLE_MEDIUM,
                                color = ON_SURFACE.argb,
                                maxLines = 1,
                            ),
                        )
                        .addContent(
                            LayoutElementBuilders.Spacer.Builder()
                                .setHeight(dp(4f))
                                .build(),
                        )
                        .addContent(
                            text(
                                text = subtitle.layoutString,
                                typography = Typography.BODY_SMALL,
                                color = ON_SURFACE_VARIANT.argb,
                                maxLines = 1,
                            ),
                        )
                        .build()
                },
                bottomSlot = {
                    textEdgeButton(
                        onClick = clickable(action = startAction),
                        colors = ButtonColors(
                            containerColor = ORANGE_CONTAINER.argb,
                            labelColor = ORANGE_ON_CONTAINER.argb,
                        ),
                        labelContent = {
                            text(text = "Start".layoutString)
                        },
                    )
                },
            )
        }
    }

    private fun buildActiveLayout(
        requestParams: RequestBuilders.TileRequest,
        active: WearActiveWorkout,
        nowMs: Long,
    ): LayoutElementBuilders.LayoutElement {
        val openAction = WearSurfaceRefresher.launchRouteAction(
            context = applicationContext,
            route = WearNavRoutes.OPENGYM_ACTIVE_SET,
        )
        val elapsedLabel = "LIVE · ${formatElapsed(active.elapsedSeconds(nowMs))}"
        val currentSet = active.currentSet
        val exerciseLabel = currentSet?.exerciseName ?: active.workoutName
        val setDetail = if (currentSet != null) {
            val weightText = if (currentSet.weightKg % 1.0 == 0.0) {
                "${currentSet.weightKg.toInt()} kg"
            } else {
                String.format(Locale.US, "%.1f kg", currentSet.weightKg)
            }
            "Set ${currentSet.setNumber}/${currentSet.totalSetsForExercise} · $weightText × ${currentSet.reps}"
        } else {
            "${active.completedSetsCount}/${active.totalSetsCount} sets done"
        }

        return materialScope(
            context = applicationContext,
            deviceConfiguration = requestParams.deviceConfiguration,
            allowDynamicTheme = true,
        ) {
            primaryLayout(
                titleSlot = {
                    text(
                        text = elapsedLabel.layoutString,
                        typography = Typography.LABEL_MEDIUM,
                        color = ORANGE_PRIMARY.argb,
                        maxLines = 1,
                    )
                },
                mainSlot = {
                    LayoutElementBuilders.Column.Builder()
                        .setWidth(expand())
                        .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
                        .addContent(
                            text(
                                text = exerciseLabel.layoutString,
                                typography = Typography.TITLE_SMALL,
                                color = ON_SURFACE.argb,
                                maxLines = 1,
                            ),
                        )
                        .addContent(
                            LayoutElementBuilders.Spacer.Builder()
                                .setHeight(dp(4f))
                                .build(),
                        )
                        .addContent(
                            text(
                                text = setDetail.layoutString,
                                typography = Typography.BODY_SMALL,
                                color = ON_SURFACE_VARIANT.argb,
                                maxLines = 1,
                            ),
                        )
                        .build()
                },
                bottomSlot = {
                    textEdgeButton(
                        onClick = clickable(action = openAction),
                        colors = ButtonColors(
                            containerColor = ORANGE_CONTAINER.argb,
                            labelColor = ORANGE_ON_CONTAINER.argb,
                        ),
                        labelContent = {
                            text(text = "Open".layoutString)
                        },
                    )
                },
            )
        }
    }

    private fun buildRestingLayout(
        requestParams: RequestBuilders.TileRequest,
        active: WearActiveWorkout,
        nowMs: Long,
    ): LayoutElementBuilders.LayoutElement {
        val remainingSec = active.remainingRestSeconds(nowMs)
        val totalSec = active.restTotalSeconds.coerceAtLeast(1)
        val progress = (remainingSec.toFloat() / totalSec.toFloat()).coerceIn(0f, 1f)
        val nextLabel = active.currentSet?.exerciseName ?: active.workoutName

        val skipAction = ActionBuilders.LoadAction.Builder().build()
        val openAction = WearSurfaceRefresher.launchRouteAction(
            context = applicationContext,
            route = WearNavRoutes.OPENGYM_REST_TIMER,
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
                        staticProgress = progress,
                        colors = ProgressIndicatorColors(
                            indicatorColor = ORANGE_PRIMARY.argb,
                            trackColor = TRACK_COLOR.argb,
                        ),
                    ),
                )
                .addContent(
                    primaryLayout(
                        titleSlot = {
                            text(
                                text = "REST".layoutString,
                                typography = Typography.LABEL_MEDIUM,
                                color = ORANGE_PRIMARY.argb,
                                maxLines = 1,
                            )
                        },
                        mainSlot = {
                            LayoutElementBuilders.Column.Builder()
                                .setWidth(expand())
                                .setHorizontalAlignment(LayoutElementBuilders.HORIZONTAL_ALIGN_CENTER)
                                .addContent(
                                    text(
                                        text = formatCountdown(remainingSec).layoutString,
                                        typography = Typography.NUMERAL_MEDIUM,
                                        color = ON_SURFACE.argb,
                                        maxLines = 1,
                                    ),
                                )
                                .addContent(
                                    text(
                                        text = nextLabel.layoutString,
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
                                        onClick = clickable(
                                            action = skipAction,
                                            id = ID_SKIP_REST,
                                        ),
                                        colors = ButtonColors(
                                            containerColor = TRACK_COLOR.argb,
                                            labelColor = ON_SURFACE.argb,
                                        ),
                                        labelContent = {
                                            text(text = "Skip".layoutString)
                                        },
                                    )
                                }
                                buttonGroupItem {
                                    textButton(
                                        onClick = clickable(action = openAction),
                                        colors = ButtonColors(
                                            containerColor = ORANGE_CONTAINER.argb,
                                            labelColor = ORANGE_ON_CONTAINER.argb,
                                        ),
                                        labelContent = {
                                            text(text = "Open".layoutString)
                                        },
                                    )
                                }
                            }
                        },
                    ),
                )
                .build()
        }
    }

    private fun formatCountdown(seconds: Int): String {
        val safe = seconds.coerceAtLeast(0)
        val mins = safe / 60
        val secs = safe % 60
        return String.format(Locale.US, "%02d:%02d", mins, secs)
    }

    private fun formatElapsed(seconds: Long): String {
        val safe = seconds.coerceAtLeast(0L)
        val mins = safe / 60L
        val secs = safe % 60L
        return String.format(Locale.US, "%02d:%02d", mins, secs)
    }

    private companion object {
        const val RESOURCES_VERSION = "1"
        const val ID_SKIP_REST = "opengym_skip_rest"

        const val ON_SURFACE = 0xFFF4F4F6.toInt()
        const val ON_SURFACE_VARIANT = 0xFFC7C6CA.toInt()
        const val TRACK_COLOR = 0xFF25262B.toInt()
        const val ORANGE_PRIMARY = 0xFFFF8A50.toInt()
        const val ORANGE_CONTAINER = 0xFFC65102.toInt()
        const val ORANGE_ON_CONTAINER = 0xFFFFEDE5.toInt()
    }
}
