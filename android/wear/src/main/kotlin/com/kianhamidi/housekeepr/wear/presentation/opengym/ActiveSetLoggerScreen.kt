package com.kianhamidi.housekeepr.wear.presentation.opengym

import androidx.compose.foundation.BorderStroke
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
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.MoreHoriz
import androidx.compose.material.icons.rounded.Remove
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableFloatStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.focus.FocusRequester
import androidx.compose.ui.focus.focusRequester
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.input.rotary.onRotaryScrollEvent
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.EdgeButton
import androidx.wear.compose.material3.EdgeButtonSize
import androidx.wear.compose.material3.FilledTonalIconButton
import androidx.wear.compose.material3.Icon
import androidx.wear.compose.material3.IconButtonDefaults
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.OutlinedButton
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.Text
import com.kianhamidi.housekeepr.wear.data.WearRepository
import com.kianhamidi.housekeepr.wear.theme.HouseKeeprWearColors
import com.kianhamidi.housekeepr.wear.theme.tabular

private enum class ActiveSetField { WEIGHT, REPS }

/**
 * S4 — Active Exercise & Set Logger Screen.
 * Supports RSB rotary input for the selected field (Weight ±2.5 kg or Reps ±1) plus -/+ buttons.
 */
@Composable
fun ActiveSetLoggerScreen(
    repository: WearRepository,
    onOpenRestTimer: () -> Unit,
    onOpenControls: () -> Unit,
    onNoActiveWorkout: () -> Unit,
) {
    val openGymState by repository.openGymState.collectAsState()
    val active = openGymState.activeWorkout
    val currentSet = active?.currentSet
    val haptics = LocalHapticFeedback.current
    val focusRequester = remember { FocusRequester() }
    var selectedField by remember { mutableStateOf(ActiveSetField.WEIGHT) }
    var rotaryAccumulator by remember { mutableFloatStateOf(0f) }

    LaunchedEffect(Unit) {
        runCatching { focusRequester.requestFocus() }
    }

    if (active == null || currentSet == null) {
        ScreenScaffold { contentPadding ->
            Box(modifier = Modifier.fillMaxSize()) {
                Column(
                    modifier = Modifier
                        .fillMaxSize()
                        .padding(
                            top = contentPadding.calculateTopPadding(),
                            bottom = 48.dp,
                            start = 16.dp,
                            end = 16.dp,
                        ),
                    horizontalAlignment = Alignment.CenterHorizontally,
                    verticalArrangement = Arrangement.Center,
                ) {
                    Text(
                        text = "No active workout",
                        style = MaterialTheme.typography.titleMedium,
                        textAlign = TextAlign.Center,
                    )
                }
                EdgeButton(
                    onClick = onNoActiveWorkout,
                    modifier = Modifier.align(Alignment.BottomCenter),
                    buttonSize = EdgeButtonSize.Small,
                ) {
                    Text("Pick Workout")
                }
            }
        }
        return
    }

    val allDone = active.sets.isNotEmpty() && active.sets.all { it.isCompleted }

    ScreenScaffold { contentPadding ->
        Box(modifier = Modifier.fillMaxSize()) {
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(
                        top = contentPadding.calculateTopPadding(),
                        bottom = 46.dp,
                        start = 12.dp,
                        end = 12.dp,
                    )
                    .onRotaryScrollEvent { event ->
                        rotaryAccumulator += event.verticalScrollPixels
                        val threshold = 48f
                        if (kotlin.math.abs(rotaryAccumulator) >= threshold) {
                            val dir = if (rotaryAccumulator > 0f) 1 else -1
                            rotaryAccumulator = 0f
                            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            if (selectedField == ActiveSetField.WEIGHT) {
                                repository.adjustCurrentSet(weightKgDelta = dir * 2.5)
                            } else {
                                repository.adjustCurrentSet(repsDelta = dir)
                            }
                        }
                        true
                    }
                    .focusRequester(focusRequester)
                    .focusable(),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.Center,
            ) {
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = "Set ${currentSet.setNumber}/${currentSet.totalSetsForExercise}",
                        style = MaterialTheme.typography.labelSmall.tabular(),
                        color = HouseKeeprWearColors.OpenGymPrimary,
                    )
                    FilledTonalIconButton(
                        onClick = onOpenControls,
                        modifier = Modifier.size(26.dp),
                        colors = IconButtonDefaults.filledTonalIconButtonColors(),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.MoreHoriz,
                            contentDescription = "Session controls",
                            modifier = Modifier.size(16.dp),
                        )
                    }
                }

                Text(
                    text = currentSet.exerciseName,
                    style = MaterialTheme.typography.titleSmall,
                    color = MaterialTheme.colorScheme.onSurface,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                    textAlign = TextAlign.Center,
                )

                Spacer(modifier = Modifier.height(4.dp))

                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(6.dp, Alignment.CenterHorizontally),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    val weightText = if (currentSet.weightKg % 1.0 == 0.0) {
                        "${currentSet.weightKg.toInt()}"
                    } else {
                        "%.1f".format(currentSet.weightKg)
                    }

                    OutlinedButton(
                        onClick = { selectedField = ActiveSetField.WEIGHT },
                        modifier = Modifier.weight(1f),
                        border = BorderStroke(
                            width = if (selectedField == ActiveSetField.WEIGHT) 2.dp else 1.dp,
                            color = if (selectedField == ActiveSetField.WEIGHT) {
                                HouseKeeprWearColors.OpenGymPrimary
                            } else {
                                HouseKeeprWearColors.OutlineVariant
                            },
                        ),
                        label = {
                            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                Text(
                                    text = weightText,
                                    style = MaterialTheme.typography.numeralSmall.tabular(),
                                    maxLines = 1,
                                )
                                Text(
                                    text = "kg",
                                    style = MaterialTheme.typography.labelSmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                        },
                    )

                    OutlinedButton(
                        onClick = { selectedField = ActiveSetField.REPS },
                        modifier = Modifier.weight(1f),
                        border = BorderStroke(
                            width = if (selectedField == ActiveSetField.REPS) 2.dp else 1.dp,
                            color = if (selectedField == ActiveSetField.REPS) {
                                HouseKeeprWearColors.OpenGymPrimary
                            } else {
                                HouseKeeprWearColors.OutlineVariant
                            },
                        ),
                        label = {
                            Column(horizontalAlignment = Alignment.CenterHorizontally) {
                                Text(
                                    text = "${currentSet.reps}",
                                    style = MaterialTheme.typography.numeralSmall.tabular(),
                                    maxLines = 1,
                                )
                                Text(
                                    text = "reps",
                                    style = MaterialTheme.typography.labelSmall,
                                    color = MaterialTheme.colorScheme.onSurfaceVariant,
                                )
                            }
                        },
                    )
                }

                Spacer(modifier = Modifier.height(4.dp))

                Row(
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    FilledTonalIconButton(
                        onClick = {
                            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            if (selectedField == ActiveSetField.WEIGHT) {
                                repository.adjustCurrentSet(weightKgDelta = -2.5)
                            } else {
                                repository.adjustCurrentSet(repsDelta = -1)
                            }
                        },
                        modifier = Modifier.size(30.dp),
                        colors = IconButtonDefaults.filledTonalIconButtonColors(),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Remove,
                            contentDescription = "Decrease",
                            modifier = Modifier.size(16.dp),
                        )
                    }

                    Text(
                        text = if (selectedField == ActiveSetField.WEIGHT) "±2.5 kg" else "±1 rep",
                        style = MaterialTheme.typography.labelSmall.tabular(),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )

                    FilledTonalIconButton(
                        onClick = {
                            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            if (selectedField == ActiveSetField.WEIGHT) {
                                repository.adjustCurrentSet(weightKgDelta = 2.5)
                            } else {
                                repository.adjustCurrentSet(repsDelta = 1)
                            }
                        },
                        modifier = Modifier.size(30.dp),
                        colors = IconButtonDefaults.filledTonalIconButtonColors(),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Add,
                            contentDescription = "Increase",
                            modifier = Modifier.size(16.dp),
                        )
                    }
                }
            }

            EdgeButton(
                onClick = {
                    if (allDone) {
                        onOpenControls()
                    } else {
                        haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                        val restSec = currentSet.restSeconds
                        repository.completeCurrentSet()
                        if (restSec > 0) {
                            onOpenRestTimer()
                        }
                    }
                },
                modifier = Modifier.align(Alignment.BottomCenter),
                buttonSize = EdgeButtonSize.Small,
                colors = ButtonDefaults.buttonColors(
                    containerColor = HouseKeeprWearColors.OpenGymContainer,
                    contentColor = HouseKeeprWearColors.OpenGymOnContainer,
                ),
            ) {
                Text(
                    text = if (allDone) "Finish" else "Complete Set",
                    maxLines = 1,
                )
            }
        }
    }
}
