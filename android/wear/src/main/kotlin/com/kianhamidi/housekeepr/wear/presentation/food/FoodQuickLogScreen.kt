package com.kianhamidi.housekeepr.wear.presentation.food

import androidx.compose.foundation.background
import androidx.compose.foundation.border
import androidx.compose.foundation.focusable
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.PaddingValues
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
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.Bolt
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.History
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.material.icons.rounded.Restaurant
import androidx.compose.material.icons.rounded.Star
import androidx.compose.material.icons.rounded.SwapHoriz
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableIntStateOf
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
import androidx.wear.compose.foundation.lazy.TransformingLazyColumn
import androidx.wear.compose.foundation.lazy.items
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.CompactButton
import androidx.wear.compose.material3.EdgeButton
import androidx.wear.compose.material3.EdgeButtonSize
import androidx.wear.compose.material3.FilledTonalButton
import androidx.wear.compose.material3.FilledTonalIconButton
import androidx.wear.compose.material3.Icon
import androidx.wear.compose.material3.IconButtonDefaults
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.SurfaceTransformation
import androidx.wear.compose.material3.Text
import androidx.wear.compose.material3.lazy.rememberTransformationSpec
import androidx.wear.compose.material3.lazy.transformedHeight
import com.kianhamidi.housekeepr.wear.data.WearFoodItem
import com.kianhamidi.housekeepr.wear.data.WearRepository
import com.kianhamidi.housekeepr.wear.theme.HouseKeeprWearColors
import com.kianhamidi.housekeepr.wear.theme.tabular

/**
 * S11: Food Quick-Log Picker Screen — Favorites, Recents, MealType cycle chip, and inline + Quick kcal stepper.
 */
@Composable
fun FoodQuickLogScreen(
    repository: WearRepository,
    onSelectFood: (String) -> Unit,
    onBack: () -> Unit,
) {
    val foodState by repository.foodState.collectAsState()
    val haptics = LocalHapticFeedback.current
    var showQuickKcalStepper by remember { mutableStateOf(false) }

    if (showQuickKcalStepper) {
        QuickKcalStepperView(
            mealTypeLabel = foodState.selectedMealType.label,
            onLog = { kcal ->
                haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                repository.logQuickKcal(kcal, foodState.selectedMealType)
                onBack()
            },
        )
        return
    }

    val listState = rememberTransformingLazyColumnState()
    val transformationSpec = rememberTransformationSpec()
    val hasAnyFoods = foodState.favorites.isNotEmpty() || foodState.recents.isNotEmpty()

    ScreenScaffold(
        scrollState = listState,
        edgeButton = {
            EdgeButton(
                onClick = { showQuickKcalStepper = true },
                buttonSize = EdgeButtonSize.Small,
                colors = ButtonDefaults.buttonColors(
                    containerColor = HouseKeeprWearColors.FoodEmerald,
                    contentColor = HouseKeeprWearColors.FoodOnEmerald,
                ),
            ) {
                Icon(
                    imageVector = Icons.Rounded.Bolt,
                    contentDescription = null,
                    modifier = Modifier.size(16.dp),
                )
                Spacer(modifier = Modifier.width(4.dp))
                Text(text = "Quick kcal")
            }
        },
    ) { contentPadding ->
        if (!hasAnyFoods) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(contentPadding)
                    .padding(horizontal = 20.dp),
                verticalArrangement = Arrangement.Center,
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                Box(
                    modifier = Modifier
                        .size(38.dp)
                        .clip(CircleShape)
                        .background(HouseKeeprWearColors.SurfaceContainer),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Restaurant,
                        contentDescription = null,
                        tint = HouseKeeprWearColors.FoodEmerald,
                        modifier = Modifier.size(20.dp),
                    )
                }
                Spacer(modifier = Modifier.height(6.dp))
                Text(
                    text = "Log favorites on phone to pin here",
                    style = MaterialTheme.typography.labelMedium,
                    color = HouseKeeprWearColors.OnSurfaceVariant,
                    textAlign = TextAlign.Center,
                )
            }
        } else {
            TransformingLazyColumn(
                state = listState,
                contentPadding = PaddingValues(
                    top = contentPadding.calculateTopPadding() + 4.dp,
                    bottom = contentPadding.calculateBottomPadding() + 8.dp,
                    start = 10.dp,
                    end = 10.dp,
                ),
                verticalArrangement = Arrangement.spacedBy(4.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier.fillMaxSize(),
            ) {
                // MealType cycle chip
                item(key = "meal_type_chip") {
                    CompactButton(
                        onClick = {
                            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            repository.cycleFoodMealType()
                        },
                        modifier = Modifier.transformedHeight(this, transformationSpec),
                        transformation = SurfaceTransformation(transformationSpec),
                        colors = ButtonDefaults.filledTonalButtonColors(
                            containerColor = HouseKeeprWearColors.SurfaceContainerHigh,
                            contentColor = HouseKeeprWearColors.FoodEmerald,
                        ),
                        icon = {
                            Icon(
                                imageVector = Icons.Rounded.SwapHoriz,
                                contentDescription = "Cycle meal type",
                                modifier = Modifier.size(14.dp),
                            )
                        },
                        label = {
                            Text(
                                text = foodState.selectedMealType.label,
                                style = MaterialTheme.typography.labelMedium,
                            )
                        },
                    )
                }

                // Hydration & caffeine quick-log chips
                item(key = "hydration_quick_row") {
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .transformedHeight(this, transformationSpec),
                        horizontalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterHorizontally),
                        verticalAlignment = Alignment.CenterVertically,
                    ) {
                        CompactButton(
                            onClick = {
                                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                repository.logWater(250)
                            },
                            label = {
                                Text(
                                    text = "+250ml",
                                    style = MaterialTheme.typography.labelSmall,
                                )
                            },
                        )
                        CompactButton(
                            onClick = {
                                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                repository.logCaffeine(95, "Coffee")
                            },
                            label = {
                                Text(
                                    text = "+Coffee",
                                    style = MaterialTheme.typography.labelSmall,
                                )
                            },
                        )
                    }
                }

                // Favorites section
                if (foodState.favorites.isNotEmpty()) {
                    item(key = "hdr_favorites") {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .transformedHeight(this, transformationSpec)
                                .padding(horizontal = 6.dp, vertical = 2.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.Star,
                                contentDescription = null,
                                tint = HouseKeeprWearColors.FoodAmber,
                                modifier = Modifier.size(12.dp),
                            )
                            Text(
                                text = "Favorites",
                                style = MaterialTheme.typography.labelSmall,
                                color = HouseKeeprWearColors.OnSurfaceVariant,
                            )
                        }
                    }

                    items(
                        items = foodState.favorites,
                        key = { "fav_${it.id}" },
                    ) { food ->
                        FoodPickerRow(
                            food = food,
                            accentSubtitle = true,
                            transformation = SurfaceTransformation(transformationSpec),
                            modifier = Modifier
                                .fillMaxWidth()
                                .transformedHeight(this, transformationSpec),
                            onClick = { onSelectFood(food.id) },
                        )
                    }
                }

                // Recents section
                if (foodState.recents.isNotEmpty()) {
                    item(key = "hdr_recents") {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .transformedHeight(this, transformationSpec)
                                .padding(horizontal = 6.dp, vertical = 2.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.History,
                                contentDescription = null,
                                tint = HouseKeeprWearColors.OnSurfaceVariant,
                                modifier = Modifier.size(12.dp),
                            )
                            Text(
                                text = "Recent",
                                style = MaterialTheme.typography.labelSmall,
                                color = HouseKeeprWearColors.OnSurfaceVariant,
                            )
                        }
                    }

                    items(
                        items = foodState.recents,
                        key = { "rec_${it.id}" },
                    ) { food ->
                        FoodPickerRow(
                            food = food,
                            accentSubtitle = false,
                            transformation = SurfaceTransformation(transformationSpec),
                            modifier = Modifier
                                .fillMaxWidth()
                                .transformedHeight(this, transformationSpec),
                            onClick = { onSelectFood(food.id) },
                        )
                    }
                }
            }
        }
    }
}

@Composable
private fun FoodPickerRow(
    food: WearFoodItem,
    accentSubtitle: Boolean,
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
            secondaryContentColor = if (accentSubtitle) {
                HouseKeeprWearColors.FoodEmerald
            } else {
                HouseKeeprWearColors.OnSurfaceVariant
            },
        ),
        label = {
            Text(
                text = food.name,
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
            )
        },
        secondaryLabel = {
            Text(
                text = "${food.kcalPerServing.toInt()} kcal · ${food.defaultServingGrams.toInt()}g",
                maxLines = 1,
                style = MaterialTheme.typography.labelSmall.tabular(),
            )
        },
    )
}

@Composable
private fun QuickKcalStepperView(
    mealTypeLabel: String,
    onLog: (Int) -> Unit,
) {
    val haptics = LocalHapticFeedback.current
    val focusRequester = remember { FocusRequester() }
    var kcal by remember { mutableIntStateOf(200) }
    var rotaryAccum by remember { mutableFloatStateOf(0f) }

    LaunchedEffect(Unit) {
        focusRequester.requestFocus()
    }

    fun stepKcal(delta: Int) {
        val next = (kcal + delta).coerceIn(25, 2000)
        if (next != kcal) {
            kcal = next
            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
        }
    }

    ScreenScaffold { contentPadding ->
        Box(modifier = Modifier.fillMaxSize()) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .onRotaryScrollEvent { event ->
                        rotaryAccum += event.verticalScrollPixels
                        val threshold = 44f
                        if (rotaryAccum >= threshold) {
                            rotaryAccum = 0f
                            stepKcal(25)
                        } else if (rotaryAccum <= -threshold) {
                            rotaryAccum = 0f
                            stepKcal(-25)
                        }
                        true
                    }
                    .focusRequester(focusRequester)
                    .focusable()
                    .padding(
                        top = contentPadding.calculateTopPadding() + 4.dp,
                        bottom = 48.dp,
                        start = 12.dp,
                        end = 12.dp,
                    ),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.SpaceEvenly,
            ) {
                Text(
                    text = "Quick kcal · $mealTypeLabel",
                    style = MaterialTheme.typography.labelMedium,
                    color = HouseKeeprWearColors.FoodEmerald,
                    maxLines = 1,
                )

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    FilledTonalIconButton(
                        onClick = { stepKcal(-25) },
                        modifier = Modifier.size(44.dp),
                        colors = IconButtonDefaults.filledTonalIconButtonColors(
                            containerColor = HouseKeeprWearColors.SurfaceContainerHigh,
                            contentColor = HouseKeeprWearColors.OnSurface,
                        ),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Remove,
                            contentDescription = "Subtract 25 kcal",
                            modifier = Modifier.size(20.dp),
                        )
                    }

                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(HouseKeeprWearColors.SurfaceContainer)
                            .border(2.dp, HouseKeeprWearColors.FoodEmerald, RoundedCornerShape(999.dp))
                            .padding(horizontal = 14.dp, vertical = 6.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        Text(
                            text = "$kcal",
                            style = MaterialTheme.typography.numeralLarge.tabular(),
                            color = HouseKeeprWearColors.FoodEmerald,
                        )
                    }

                    FilledTonalIconButton(
                        onClick = { stepKcal(25) },
                        modifier = Modifier.size(44.dp),
                        colors = IconButtonDefaults.filledTonalIconButtonColors(
                            containerColor = HouseKeeprWearColors.SurfaceContainerHigh,
                            contentColor = HouseKeeprWearColors.OnSurface,
                        ),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Add,
                            contentDescription = "Add 25 kcal",
                            modifier = Modifier.size(20.dp),
                        )
                    }
                }

                Text(
                    text = "Rotate for ±25 kcal",
                    style = MaterialTheme.typography.labelSmall,
                    color = HouseKeeprWearColors.OnSurfaceVariant,
                )
            }

            EdgeButton(
                onClick = { onLog(kcal) },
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
                    text = "Log $kcal",
                    style = MaterialTheme.typography.labelMedium.tabular(),
                )
            }
        }
    }
}
