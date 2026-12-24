package com.kianhamidi.housekeepr.wear.presentation.coffee

import androidx.compose.foundation.Canvas
import androidx.compose.foundation.background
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
import androidx.compose.foundation.shape.CircleShape
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.rememberCoroutineScope
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.geometry.CornerRadius
import androidx.compose.ui.geometry.Offset
import androidx.compose.ui.geometry.Size
import androidx.compose.ui.graphics.Color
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
import androidx.wear.compose.material3.ListHeader
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.SurfaceTransformation
import androidx.wear.compose.material3.Text
import androidx.wear.compose.material3.lazy.rememberTransformationSpec
import androidx.wear.compose.material3.lazy.transformedHeight
import com.kianhamidi.housekeepr.wear.data.WearCoffeeLayer
import com.kianhamidi.housekeepr.wear.data.WearRepository
import com.kianhamidi.housekeepr.wear.theme.HouseKeeprWearColors
import com.kianhamidi.housekeepr.wear.theme.tabular
import kotlinx.coroutines.delay
import kotlinx.coroutines.launch

/**
 * S7 — Coffee Picker & Spinner Screen.
 * Features a layered cup preview, animated Spin randomizer, RSB recipe cycling, and All Recipes view.
 */
@Composable
fun CoffeePickerScreen(
    repository: WearRepository,
    onOpenYield: (String) -> Unit,
    onStartBrew: (String) -> Unit,
) {
    val coffeeState by repository.coffeeState.collectAsState()
    val recipe = coffeeState.selectedRecipe
    val haptics = LocalHapticFeedback.current
    val scope = rememberCoroutineScope()
    val focusRequester = remember { FocusRequester() }

    var showAllRecipes by remember { mutableStateOf(false) }
    var isSpinning by remember { mutableStateOf(false) }
    var rotaryAccum by remember { mutableFloatStateOf(0f) }

    if (showAllRecipes) {
        val listState = rememberTransformingLazyColumnState()
        val transformationSpec = rememberTransformationSpec()
        ScreenScaffold(
            scrollState = listState,
            edgeButton = {
                EdgeButton(
                    onClick = { showAllRecipes = false },
                    buttonSize = EdgeButtonSize.Small,
                ) {
                    Text("Back")
                }
            },
        ) { contentPadding ->
            TransformingLazyColumn(
                state = listState,
                contentPadding = contentPadding,
                modifier = Modifier.fillMaxSize(),
            ) {
                item {
                    ListHeader(
                        modifier = Modifier.transformedHeight(this, transformationSpec),
                        transformation = SurfaceTransformation(transformationSpec),
                    ) {
                        Text(
                            text = "All Recipes",
                            color = HouseKeeprWearColors.CoffeeCrema,
                        )
                    }
                }
                items(coffeeState.recipes, key = { it.id }) { item ->
                    FilledTonalButton(
                        onClick = {
                            repository.selectCoffeeRecipe(item.id)
                            showAllRecipes = false
                        },
                        modifier = Modifier
                            .fillMaxWidth()
                            .transformedHeight(this, transformationSpec),
                        transformation = SurfaceTransformation(transformationSpec),
                        icon = {
                            val dotColor = item.layers.firstOrNull()?.let { Color(it.colorArgb) }
                                ?: HouseKeeprWearColors.CoffeeCrema
                            Box(
                                modifier = Modifier
                                    .size(14.dp)
                                    .clip(CircleShape)
                                    .background(dotColor),
                            )
                        },
                        label = {
                            Text(
                                text = item.displayName,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        },
                        secondaryLabel = {
                            Text(
                                text = "${item.defaultYieldMl} ml · ${item.brewSteps.size} steps",
                                style = MaterialTheme.typography.labelSmall.tabular(),
                                maxLines = 1,
                            )
                        },
                    )
                }
            }
        }
        return
    }

    LaunchedEffect(Unit) {
        runCatching { focusRequester.requestFocus() }
    }

    ScreenScaffold { contentPadding ->
        Box(modifier = Modifier.fillMaxSize()) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(
                        top = contentPadding.calculateTopPadding(),
                        bottom = 48.dp,
                        start = 12.dp,
                        end = 12.dp,
                    )
                    .onRotaryScrollEvent { event ->
                        rotaryAccum += event.verticalScrollPixels
                        if (kotlin.math.abs(rotaryAccum) >= 56f) {
                            val dir = if (rotaryAccum > 0f) 1 else -1
                            rotaryAccum = 0f
                            val recipes = coffeeState.recipes
                            if (recipes.isNotEmpty()) {
                                val currentIdx = recipes.indexOfFirst { it.id == recipe.id }.coerceAtLeast(0)
                                val nextIdx = (currentIdx + dir + recipes.size) % recipes.size
                                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                repository.selectCoffeeRecipe(recipes[nextIdx].id)
                            }
                        }
                        true
                    }
                    .focusRequester(focusRequester)
                    .focusable(),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
            ) {
                CoffeeLayerCupPreview(
                    layers = recipe.layers,
                    modifier = Modifier.size(width = 48.dp, height = 36.dp),
                )

                Spacer(modifier = Modifier.height(6.dp))

                Text(
                    text = recipe.displayName,
                    style = MaterialTheme.typography.titleMedium,
                    color = MaterialTheme.colorScheme.onSurface,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    textAlign = TextAlign.Center,
                )

                Text(
                    text = "${coffeeState.selectedYieldMl} ml · ${recipe.brewSteps.size} steps",
                    style = MaterialTheme.typography.labelSmall.tabular(),
                    color = HouseKeeprWearColors.CoffeeCrema,
                )

                Spacer(modifier = Modifier.height(6.dp))

                Row(
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    CompactButton(
                        onClick = { showAllRecipes = true },
                        colors = ButtonDefaults.filledTonalButtonColors(),
                        label = { Text("Recipes", maxLines = 1) },
                    )
                    CompactButton(
                        onClick = { onOpenYield(recipe.id) },
                        colors = ButtonDefaults.filledTonalButtonColors(),
                        label = { Text("Ratio", maxLines = 1) },
                    )
                    CompactButton(
                        onClick = { onStartBrew(recipe.id) },
                        colors = ButtonDefaults.buttonColors(
                            containerColor = HouseKeeprWearColors.CoffeeCrema,
                            contentColor = HouseKeeprWearColors.CoffeeOnCrema,
                        ),
                        label = { Text("Brew", maxLines = 1) },
                    )
                }
            }

            EdgeButton(
                onClick = {
                    if (isSpinning) return@EdgeButton
                    isSpinning = true
                    scope.launch {
                        repeat(4) {
                            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            repository.spinCoffeeRecipe()
                            delay(90L)
                        }
                        haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                        isSpinning = false
                    }
                },
                modifier = Modifier.align(Alignment.BottomCenter),
                buttonSize = EdgeButtonSize.Small,
                colors = ButtonDefaults.buttonColors(
                    containerColor = HouseKeeprWearColors.CoffeeCrema,
                    contentColor = HouseKeeprWearColors.CoffeeOnCrema,
                ),
            ) {
                Text(if (isSpinning) "Spinning…" else "Spin")
            }
        }
    }
}

@Composable
private fun CoffeeLayerCupPreview(
    layers: List<WearCoffeeLayer>,
    modifier: Modifier = Modifier,
) {
    val totalParts = layers.sumOf { it.partsRatio }.coerceAtLeast(0.001)
    Canvas(modifier = modifier) {
        val corner = CornerRadius(10f, 10f)
        drawRoundRect(
            color = Color(0xFF25262B),
            cornerRadius = corner,
        )
        var currentBottom = size.height
        // Draw layers from bottom (espresso) to top (foam)
        layers.forEach { layer ->
            val layerHeight = ((layer.partsRatio / totalParts) * size.height).toFloat()
            val top = (currentBottom - layerHeight).coerceAtLeast(0f)
            drawRect(
                color = Color(layer.colorArgb),
                topLeft = Offset(3f, top),
                size = Size((size.width - 6f).coerceAtLeast(0f), (currentBottom - top).coerceAtLeast(1f)),
            )
            currentBottom = top
        }
    }
}
