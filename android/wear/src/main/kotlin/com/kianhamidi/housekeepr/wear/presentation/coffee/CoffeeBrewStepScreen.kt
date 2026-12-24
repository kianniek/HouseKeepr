package com.kianhamidi.housekeepr.wear.presentation.coffee

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableIntStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.CircularProgressIndicator
import androidx.wear.compose.material3.CompactButton
import androidx.wear.compose.material3.EdgeButton
import androidx.wear.compose.material3.EdgeButtonSize
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.ProgressIndicatorDefaults
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.Text
import com.kianhamidi.housekeepr.wear.data.WearRepository
import com.kianhamidi.housekeepr.wear.theme.HouseKeeprWearColors
import com.kianhamidi.housekeepr.wear.theme.tabular
import kotlinx.coroutines.delay

/**
 * S9 — Coffee Brew Step & Timer Screen.
 * Shows step progress, optional temperature badge, live countdown ring + Start/Pause/Reset, and Done/Next Step.
 */
@Composable
fun CoffeeBrewStepScreen(
    repository: WearRepository,
    onBrewDone: () -> Unit,
) {
    val coffeeState by repository.coffeeState.collectAsState()
    val recipe = coffeeState.selectedRecipe
    val steps = recipe.brewSteps
    val stepIndex = coffeeState.activeStepIndex.coerceIn(0, (steps.size - 1).coerceAtLeast(0))
    val step = steps.getOrNull(stepIndex)
    val isLastStep = stepIndex >= steps.size - 1
    val haptics = LocalHapticFeedback.current

    val stepDuration = step?.durationSeconds ?: 0
    var remainingSeconds by remember(recipe.id, stepIndex) { mutableIntStateOf(stepDuration) }
    var isRunning by remember(recipe.id, stepIndex) { mutableStateOf(false) }

    LaunchedEffect(recipe.id, stepIndex, isRunning) {
        if (!isRunning || stepDuration <= 0) return@LaunchedEffect
        repository.setCoffeeStepTimer(remainingSeconds)
        while (isRunning && remainingSeconds > 0) {
            delay(1000L)
            remainingSeconds = (remainingSeconds - 1).coerceAtLeast(0)
        }
        if (remainingSeconds == 0 && isRunning) {
            isRunning = false
            repository.setCoffeeStepTimer(null)
            haptics.performHapticFeedback(HapticFeedbackType.LongPress)
        }
    }

    val progress = if (stepDuration > 0) {
        (remainingSeconds.toFloat() / stepDuration.toFloat()).coerceIn(0f, 1f)
    } else {
        1f
    }

    ScreenScaffold { contentPadding ->
        Box(modifier = Modifier.fillMaxSize()) {
            if (stepDuration > 0) {
                CircularProgressIndicator(
                    progress = { progress },
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(4.dp),
                    startAngle = 270f,
                    endAngle = 270f,
                    strokeWidth = 4.dp,
                    colors = ProgressIndicatorDefaults.colors(
                        indicatorColor = HouseKeeprWearColors.CoffeeCrema,
                        trackColor = HouseKeeprWearColors.SurfaceContainerHigh,
                    ),
                )
            }

            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(
                        top = contentPadding.calculateTopPadding(),
                        bottom = 48.dp,
                        start = 18.dp,
                        end = 18.dp,
                    ),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
            ) {
                val tempSuffix = step?.targetTemperatureCelsius?.let { " · ${it}°C" }.orEmpty()
                Text(
                    text = "Step ${stepIndex + 1}/${steps.size.coerceAtLeast(1)}$tempSuffix",
                    style = MaterialTheme.typography.labelSmall.tabular(),
                    color = HouseKeeprWearColors.CoffeeCrema,
                )

                Text(
                    text = step?.title ?: recipe.displayName,
                    style = MaterialTheme.typography.titleSmall,
                    color = MaterialTheme.colorScheme.onSurface,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    textAlign = TextAlign.Center,
                )

                if (!step?.description.isNullOrBlank()) {
                    Text(
                        text = step!!.description,
                        style = MaterialTheme.typography.bodySmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 2,
                        overflow = TextOverflow.Ellipsis,
                        textAlign = TextAlign.Center,
                    )
                }

                if (stepDuration > 0) {
                    Spacer(modifier = Modifier.height(4.dp))
                    val mins = remainingSeconds / 60
                    val secs = remainingSeconds % 60
                    Text(
                        text = "%02d:%02d".format(mins, secs),
                        style = MaterialTheme.typography.numeralMedium.tabular(),
                        color = MaterialTheme.colorScheme.onSurface,
                    )

                    Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                        CompactButton(
                            onClick = {
                                if (remainingSeconds == 0) remainingSeconds = stepDuration
                                isRunning = !isRunning
                                if (!isRunning) repository.setCoffeeStepTimer(null)
                            },
                            colors = ButtonDefaults.filledTonalButtonColors(),
                            label = {
                                Text(if (isRunning) "Pause" else "Start ${remainingSeconds}s")
                            },
                        )
                        if (remainingSeconds != stepDuration) {
                            CompactButton(
                                onClick = {
                                    isRunning = false
                                    remainingSeconds = stepDuration
                                    repository.setCoffeeStepTimer(null)
                                },
                                colors = ButtonDefaults.filledTonalButtonColors(),
                                label = { Text("Reset") },
                            )
                        }
                    }
                }
            }

            EdgeButton(
                onClick = {
                    isRunning = false
                    repository.setCoffeeStepTimer(null)
                    if (isLastStep) {
                        repository.advanceCoffeeStep(0)
                        onBrewDone()
                    } else {
                        repository.advanceCoffeeStep(stepIndex + 1)
                    }
                },
                modifier = Modifier.align(Alignment.BottomCenter),
                buttonSize = EdgeButtonSize.Small,
                colors = ButtonDefaults.buttonColors(
                    containerColor = HouseKeeprWearColors.CoffeeCrema,
                    contentColor = HouseKeeprWearColors.CoffeeOnCrema,
                ),
            ) {
                Text(if (isLastStep) "Done" else "Next Step")
            }
        }
    }
}
