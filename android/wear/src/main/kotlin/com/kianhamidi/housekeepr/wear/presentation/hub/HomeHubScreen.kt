package com.kianhamidi.housekeepr.wear.presentation.hub

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.PaddingValues
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CloudOff
import androidx.compose.material.icons.rounded.Coffee
import androidx.compose.material.icons.rounded.FitnessCenter
import androidx.compose.material.icons.rounded.Restaurant
import androidx.compose.material.icons.rounded.ShoppingCart
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.graphics.vector.ImageVector
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextOverflow
import com.kianhamidi.housekeepr.wear.R
import androidx.compose.ui.unit.dp
import androidx.wear.compose.foundation.lazy.TransformingLazyColumn
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.CompactButton
import androidx.wear.compose.material3.FilledTonalButton
import androidx.wear.compose.material3.Icon
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.SurfaceTransformation
import androidx.wear.compose.material3.Text
import androidx.wear.compose.material3.lazy.rememberTransformationSpec
import androidx.wear.compose.material3.lazy.transformedHeight
import com.kianhamidi.housekeepr.wear.data.WearRepository
import com.kianhamidi.housekeepr.wear.theme.HouseKeeprWearColors
import com.kianhamidi.housekeepr.wear.theme.tabular
import kotlinx.coroutines.delay

/**
 * S0: HouseKeepr Quick Hub — single-glance entry point to the 4 Wear OS modules.
 */
@Composable
fun HomeHubScreen(
    repository: WearRepository,
    onOpenShopping: () -> Unit,
    onOpenGym: () -> Unit,
    onOpenCoffee: () -> Unit,
    onOpenFood: () -> Unit,
    onRequestSync: () -> Unit,
) {
    val syncMeta by repository.syncMeta.collectAsState()
    val shoppingState by repository.shoppingState.collectAsState()
    val openGymState by repository.openGymState.collectAsState()
    val coffeeState by repository.coffeeState.collectAsState()
    val foodState by repository.foodState.collectAsState()

    val activeWorkout = openGymState.activeWorkout
    var nowMs by remember { mutableLongStateOf(System.currentTimeMillis()) }
    LaunchedEffect(activeWorkout != null) {
        while (activeWorkout != null) {
            nowMs = System.currentTimeMillis()
            delay(1000L)
        }
    }

    val listState = rememberTransformingLazyColumnState()
    val transformationSpec = rememberTransformationSpec()

    val shoppingSubtitle = if (shoppingState.uncheckedCount == 0) {
        "All checked"
    } else {
        "${shoppingState.uncheckedCount} left"
    }

    val openGymSubtitle = if (activeWorkout != null) {
        val elapsed = formatMmSs(activeWorkout.elapsedSeconds(nowMs))
        val restRem = activeWorkout.remainingRestSeconds(nowMs)
        if (restRem > 0) "LIVE · $elapsed · Rest ${formatMmSs(restRem.toLong())}"
        else "LIVE · $elapsed · ${activeWorkout.workoutName}"
    } else {
        val nextRoutine = openGymState.templates.firstOrNull { it.isFavorite }
            ?: openGymState.templates.firstOrNull()
        if (nextRoutine != null) "${nextRoutine.name} · Ready" else "Ready to train"
    }

    val coffeeSubtitle = "${coffeeState.selectedRecipe.displayName} · ${coffeeState.selectedYieldMl} ml"
    val foodSubtitle = "${formatKcal(foodState.totalKcal)} / ${formatKcal(foodState.dailyKcalGoal)} kcal"

    ScreenScaffold(
        scrollState = listState,
    ) { contentPadding ->
        TransformingLazyColumn(
            state = listState,
            contentPadding = PaddingValues(
                top = contentPadding.calculateTopPadding() + 4.dp,
                bottom = contentPadding.calculateBottomPadding() + 16.dp,
                start = 10.dp,
                end = 10.dp,
            ),
            verticalArrangement = Arrangement.spacedBy(6.dp),
            modifier = Modifier.fillMaxSize(),
        ) {
            // Offline / Cached status chip
            if (!syncMeta.isPhoneConnected) {
                item(key = "offline_chip") {
                    CompactButton(
                        onClick = onRequestSync,
                        modifier = Modifier.transformedHeight(this, transformationSpec),
                        transformation = SurfaceTransformation(transformationSpec),
                        colors = ButtonDefaults.filledTonalButtonColors(
                            containerColor = HouseKeeprWearColors.SurfaceContainerHigh,
                            contentColor = HouseKeeprWearColors.Error,
                        ),
                        icon = {
                            Icon(
                                imageVector = Icons.Rounded.CloudOff,
                                contentDescription = "Offline",
                                modifier = Modifier.size(14.dp),
                            )
                        },
                        label = {
                            Text(
                                text = if (syncMeta.pendingMutationsCount > 0) {
                                    "Offline · ${syncMeta.pendingMutationsCount} queued"
                                } else {
                                    "Cached · Tap to sync"
                                },
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                style = MaterialTheme.typography.labelSmall.tabular(),
                            )
                        },
                    )
                }
            }

            // If OpenGym has an active workout, promote it to the top with standout tertiary/orange styling
            if (activeWorkout != null) {
                item(key = "opengym_live") {
                    Button(
                        onClick = onOpenGym,
                        modifier = Modifier
                            .fillMaxWidth()
                            .transformedHeight(this, transformationSpec),
                        transformation = SurfaceTransformation(transformationSpec),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = HouseKeeprWearColors.FoodEmerald,
                            contentColor = HouseKeeprWearColors.FoodOnEmerald,
                            secondaryContentColor = HouseKeeprWearColors.FoodOnEmerald,
                        ),
                        icon = {
                            ModuleBadgeIcon(
                                icon = Icons.Rounded.FitnessCenter,
                                containerColor = HouseKeeprWearColors.OpenGymContainer,
                                iconTint = HouseKeeprWearColors.OpenGymOnContainer,
                            )
                        },
                        label = {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(5.dp),
                            ) {
                                Box(
                                    modifier = Modifier
                                        .size(6.dp)
                                        .clip(CircleShape)
                                        .background(HouseKeeprWearColors.OpenGymContainer),
                                )
                                Text(
                                    text = stringResource(R.string.opengym_module_name),
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                        },
                        secondaryLabel = {
                            Text(
                                text = openGymSubtitle,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                                style = MaterialTheme.typography.labelSmall.tabular(),
                            )
                        },
                    )
                }
            }

            // 1. Shopping List
            item(key = "shopping") {
                HubModuleRow(
                    title = "Shopping List",
                    subtitle = shoppingSubtitle,
                    subtitleColor = HouseKeeprWearColors.ShoppingPrimary,
                    icon = Icons.Rounded.ShoppingCart,
                    iconContainerColor = HouseKeeprWearColors.ShoppingContainer,
                    iconTint = HouseKeeprWearColors.ShoppingPrimary,
                    transformation = SurfaceTransformation(transformationSpec),
                    modifier = Modifier
                        .fillMaxWidth()
                        .transformedHeight(this, transformationSpec),
                    onClick = onOpenShopping,
                )
            }

            // 2. OpenGym (normal position when idle)
            if (activeWorkout == null) {
                item(key = "opengym") {
                    HubModuleRow(
                        title = stringResource(R.string.opengym_module_name),
                        subtitle = openGymSubtitle,
                        subtitleColor = HouseKeeprWearColors.OpenGymPrimary,
                        icon = Icons.Rounded.FitnessCenter,
                        iconContainerColor = HouseKeeprWearColors.OpenGymContainer,
                        iconTint = HouseKeeprWearColors.OpenGymOnContainer,
                        transformation = SurfaceTransformation(transformationSpec),
                        modifier = Modifier
                            .fillMaxWidth()
                            .transformedHeight(this, transformationSpec),
                        onClick = onOpenGym,
                    )
                }
            }

            // 3. Coffee Picker
            item(key = "coffee") {
                HubModuleRow(
                    title = "Coffee Picker",
                    subtitle = coffeeSubtitle,
                    subtitleColor = HouseKeeprWearColors.CoffeeCrema,
                    icon = Icons.Rounded.Coffee,
                    iconContainerColor = HouseKeeprWearColors.CoffeeEspresso,
                    iconTint = HouseKeeprWearColors.CoffeeCrema,
                    transformation = SurfaceTransformation(transformationSpec),
                    modifier = Modifier
                        .fillMaxWidth()
                        .transformedHeight(this, transformationSpec),
                    onClick = onOpenCoffee,
                )
            }

            // 4. Food Tracker
            item(key = "food") {
                HubModuleRow(
                    title = stringResource(R.string.food_tracker_module_name),
                    subtitle = foodSubtitle,
                    subtitleColor = if (foodState.isOverTarget) {
                        HouseKeeprWearColors.FoodOverTarget
                    } else {
                        HouseKeeprWearColors.FoodEmerald
                    },
                    icon = Icons.Rounded.Restaurant,
                    iconContainerColor = HouseKeeprWearColors.FoodContainer,
                    iconTint = HouseKeeprWearColors.FoodEmerald,
                    transformation = SurfaceTransformation(transformationSpec),
                    modifier = Modifier
                        .fillMaxWidth()
                        .transformedHeight(this, transformationSpec),
                    onClick = onOpenFood,
                )
            }
        }
    }
}

@Composable
private fun HubModuleRow(
    title: String,
    subtitle: String,
    subtitleColor: Color,
    icon: ImageVector,
    iconContainerColor: Color,
    iconTint: Color,
    transformation: SurfaceTransformation,
    modifier: Modifier = Modifier,
    onClick: () -> Unit,
) {
    FilledTonalButton(
        onClick = onClick,
        modifier = modifier,
        transformation = transformation,
        colors = ButtonDefaults.filledTonalButtonColors(
            containerColor = HouseKeeprWearColors.SurfaceContainer,
            contentColor = HouseKeeprWearColors.OnSurface,
            secondaryContentColor = subtitleColor,
        ),
        icon = {
            ModuleBadgeIcon(
                icon = icon,
                containerColor = iconContainerColor,
                iconTint = iconTint,
            )
        },
        label = {
            Text(
                text = title,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        },
        secondaryLabel = {
            Text(
                text = subtitle,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                style = MaterialTheme.typography.labelSmall.tabular(),
            )
        },
    )
}

@Composable
private fun ModuleBadgeIcon(
    icon: ImageVector,
    containerColor: Color,
    iconTint: Color,
) {
    Box(
        modifier = Modifier
            .size(28.dp)
            .clip(CircleShape)
            .background(containerColor),
        contentAlignment = Alignment.Center,
    ) {
        Icon(
            imageVector = icon,
            contentDescription = null,
            tint = iconTint,
            modifier = Modifier.size(16.dp),
        )
    }
}

private fun formatMmSs(totalSeconds: Long): String {
    val safe = totalSeconds.coerceAtLeast(0L)
    val mins = safe / 60L
    val secs = safe % 60L
    return "%02d:%02d".format(mins, secs)
}

private fun formatKcal(kcal: Int): String = "%,d".format(kcal)
