package com.kianhamidi.housekeepr.wear.presentation.food

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableDoubleStateOf
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.rotary.onRotaryScrollEvent
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.CompactButton
import androidx.wear.compose.material3.EdgeButton
import androidx.wear.compose.material3.EdgeButtonSize
import androidx.wear.compose.material3.Icon
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.Text
import com.kianhamidi.housekeepr.wear.data.WearRepository
import com.kianhamidi.housekeepr.wear.theme.HouseKeeprWearColors
import com.kianhamidi.housekeepr.wear.theme.tabular
import kotlinx.coroutines.delay
import kotlin.math.roundToInt

private val PORTION_MULTIPLIERS = listOf(0.5, 1.0, 1.5, 2.0)

/**
 * S12: Serving Portion Confirmation Screen — rotary multiplier scaling & live P/C/F telemetry.
 */
@Composable
fun FoodPortionConfirmScreen(
    repository: WearRepository,
    foodId: String,
    onDone: () -> Unit,
) {
    val foodState by repository.foodState.collectAsState()
    val food = remember(foodState, foodId) {
        (foodState.favorites + foodState.recents).firstOrNull { it.id == foodId }
    }
    val haptics = LocalHapticFeedback.current
    val focusRequester = remember { FocusRequester() }

    var multiplier by remember(foodId) { mutableDoubleStateOf(1.0) }
    var rotaryAccum by remember { mutableFloatStateOf(0f) }
    var loggedConfirmation by remember { mutableStateOf(false) }

    LaunchedEffect(Unit) {
        focusRequester.requestFocus()
    }

    LaunchedEffect(loggedConfirmation) {
        if (loggedConfirmation) {
            delay(850L)
            onDone()
        }
    }

    if (food == null) {
        ScreenScaffold {
            Box(
                modifier = Modifier.fillMaxSize(),
                contentAlignment = Alignment.Center,
            ) {
                Text(
                    text = "Food not found",
                    style = MaterialTheme.typography.titleSmall,
                    color = HouseKeeprWearColors.OnSurfaceVariant,
                )
            }
        }
        return
    }

    val scaledGrams = (food.defaultServingGrams * multiplier).roundToInt()
    val scaledKcal = (food.kcalPerServing * multiplier).roundToInt()
    val scaledProtein = (food.proteinPerServing * multiplier).roundToInt()
    val scaledCarbs = (food.carbsPerServing * multiplier).roundToInt()
    val scaledFat = (food.fatPerServing * multiplier).roundToInt()

    fun stepMultiplier(delta: Double) {
        val next = ((multiplier + delta) * 4.0).roundToInt() / 4.0
        val clamped = next.coerceIn(0.25, 4.0)
        if (clamped != multiplier) {
            multiplier = clamped
            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        }
    }

    if (loggedConfirmation) {
        ScreenScaffold {
            Box(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(16.dp)
                    .border(3.dp, HouseKeeprWearColors.FoodEmerald, CircleShape),
                contentAlignment = Alignment.Center,
            ) {
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    Box(
                        modifier = Modifier
                            .size(44.dp)
                            .clip(CircleShape)
                            .background(HouseKeeprWearColors.SurfaceContainerHigh),
                        contentAlignment = Alignment.Center,
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.CheckCircle,
                            contentDescription = null,
                            tint = HouseKeeprWearColors.FoodEmerald,
                            modifier = Modifier.size(24.dp),
                        )
                    }
                    Text(
                        text = "Logged",
                        style = MaterialTheme.typography.titleMedium,
                        color = HouseKeeprWearColors.OnSurface,
                    )
                    Text(
                        text = "${foodState.remainingKcal} kcal left",
                        style = MaterialTheme.typography.labelMedium.tabular(),
                        color = HouseKeeprWearColors.FoodEmerald,
                    )
                }
            }
        }
        return
    }

    ScreenScaffold { contentPadding ->
        Box(modifier = Modifier.fillMaxSize()) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .onRotaryScrollEvent { event ->
                        rotaryAccum += event.verticalScrollPixels
                        val threshold = 48f
                        if (rotaryAccum >= threshold) {
                            rotaryAccum = 0f
                            stepMultiplier(0.25)
                        } else if (rotaryAccum <= -threshold) {
                            rotaryAccum = 0f
                            stepMultiplier(-0.25)
                        }
                        true
                    }
                    .focusRequester(focusRequester)
                    .focusable()
                    .padding(
                        top = contentPadding.calculateTopPadding() + 2.dp,
                        bottom = 48.dp,
                        start = 10.dp,
                        end = 10.dp,
                    ),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.SpaceEvenly,
            ) {
                // Food title & meal + grams subtitle
                Column(
                    horizontalAlignment = Alignment.CenterHorizontally,
                    modifier = Modifier.padding(horizontal = 10.dp),
                ) {
                    Text(
                        text = food.name,
                        style = MaterialTheme.typography.titleSmall,
                        color = HouseKeeprWearColors.OnSurface,
                        textAlign = TextAlign.Center,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    Text(
                        text = "${foodState.selectedMealType.label} · ${scaledGrams}g (${formatMultiplier(multiplier)})",
                        style = MaterialTheme.typography.labelSmall.tabular(),
                        color = HouseKeeprWearColors.FoodEmerald,
                        maxLines = 1,
                    )
                }

                // Equator multiplier chips (0.5x, 1x, 1.5x, 2x)
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(3.dp, Alignment.CenterHorizontally),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    PORTION_MULTIPLIERS.forEach { preset ->
                        val selected = multiplier == preset
                        CompactButton(
                            onClick = {
                                multiplier = preset
                                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            },
                            modifier = if (selected) {
                                Modifier.border(1.dp, HouseKeeprWearColors.FoodEmerald, RoundedCornerShape(999.dp))
                            } else {
                                Modifier
                            },
                            colors = ButtonDefaults.filledTonalButtonColors(
                                containerColor = if (selected) {
                                    HouseKeeprWearColors.SurfaceContainerHigh
                                } else {
                                    HouseKeeprWearColors.SurfaceContainer
                                },
                                contentColor = if (selected) {
                                    HouseKeeprWearColors.FoodEmerald
                                } else {
                                    HouseKeeprWearColors.OnSurfaceVariant
                                },
                            ),
                            label = {
                                Text(
                                    text = formatMultiplier(preset),
                                    style = MaterialTheme.typography.labelSmall.tabular(),
                                )
                            },
                        )
                    }
                }

                // Live scaled telemetry strip
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(
                        text = "$scaledKcal kcal",
                        style = MaterialTheme.typography.titleMedium.tabular(),
                        color = HouseKeeprWearColors.OnSurface,
                    )
                    Row(
                        horizontalArrangement = Arrangement.spacedBy(5.dp),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        Text(
                            text = "P ${scaledProtein}g",
                            style = MaterialTheme.typography.labelSmall.tabular(),
                            color = HouseKeeprWearColors.FoodProtein,
                        )
                        Text(
                            text = "·",
                            style = MaterialTheme.typography.labelSmall,
                            color = HouseKeeprWearColors.Outline,
                        )
                        Text(
                            text = "C ${scaledCarbs}g",
                            style = MaterialTheme.typography.labelSmall.tabular(),
                            color = HouseKeeprWearColors.FoodCarbs,
                        )
                        Text(
                            text = "·",
                            style = MaterialTheme.typography.labelSmall,
                            color = HouseKeeprWearColors.Outline,
                        )
                        Text(
                            text = "F ${scaledFat}g",
                            style = MaterialTheme.typography.labelSmall.tabular(),
                            color = HouseKeeprWearColors.FoodFat,
                        )
                    }
                }
            }

            EdgeButton(
                onClick = {
                    haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                    repository.logFoodItem(
                        food = food,
                        multiplier = multiplier,
                        mealType = foodState.selectedMealType,
                    )
                    loggedConfirmation = true
                },
                modifier = Modifier.align(Alignment.BottomCenter),
                buttonSize = EdgeButtonSize.Small,
                colors = ButtonDefaults.buttonColors(
                    containerColor = HouseKeeprWearColors.FoodEmerald,
                    contentColor = HouseKeeprWearColors.FoodOnEmerald,
                ),
            ) {
                Icon(
                    imageVector = Icons.Rounded.Check,
                    contentDescription = null,
                    modifier = Modifier.size(16.dp),
                )
                Spacer(modifier = Modifier.width(4.dp))
                Text(
                    text = "Log · $scaledKcal",
                    style = MaterialTheme.typography.labelMedium.tabular(),
                )
            }
        }
    }
}

private fun formatMultiplier(mult: Double): String =
    if (mult % 1.0 == 0.0) "${mult.toInt()}×" else "${mult}×"
