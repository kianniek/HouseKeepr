package com.kianhamidi.housekeepr.wear.presentation.opengym

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.Pause
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.runtime.Composable
import androidx.compose.runtime.LaunchedEffect
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableLongStateOf
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.EdgeButton
import androidx.wear.compose.material3.EdgeButtonSize
import androidx.wear.compose.material3.FilledTonalButton
import androidx.wear.compose.material3.Icon
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.Text
import com.kianhamidi.housekeepr.wear.data.WearRepository
import com.kianhamidi.housekeepr.wear.theme.HouseKeeprWearColors
import com.kianhamidi.housekeepr.wear.theme.tabular
import kotlinx.coroutines.delay

/**
 * S6 — Workout Session Controls & Post-Workout Summary Screen.
 */
@Composable
fun WorkoutControlsSummaryScreen(
    repository: WearRepository,
    onDone: () -> Unit,
) {
    val openGymState by repository.openGymState.collectAsState()
    val active = openGymState.activeWorkout
    var nowMs by remember { mutableLongStateOf(System.currentTimeMillis()) }
    var finishedSnapshot by remember { mutableStateOf<Triple<String, String, String>?>(null) }

    LaunchedEffect(active?.isPaused) {
        while (active != null && !active.isPaused) {
            nowMs = System.currentTimeMillis()
            delay(1000L)
        }
    }

    val summary = finishedSnapshot
    if (summary != null || active == null) {
        val (title, durationStr, statsStr) = summary ?: Triple("Workout Saved", "00:00", "0 sets")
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
                    Icon(
                        imageVector = Icons.Rounded.CheckCircle,
                        contentDescription = "Complete",
                        tint = HouseKeeprWearColors.FoodEmerald,
                    )
                    Spacer(modifier = Modifier.height(4.dp))
                    Text(
                        text = title,
                        style = MaterialTheme.typography.titleSmall,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        textAlign = TextAlign.Center,
                    )
                    Text(
                        text = durationStr,
                        style = MaterialTheme.typography.numeralMedium.tabular(),
                        color = HouseKeeprWearColors.FoodEmerald,
                    )
                    Text(
                        text = statsStr,
                        style = MaterialTheme.typography.labelSmall.tabular(),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        textAlign = TextAlign.Center,
                    )
                }

                EdgeButton(
                    onClick = onDone,
                    modifier = Modifier.align(Alignment.BottomCenter),
                    buttonSize = EdgeButtonSize.Small,
                    colors = ButtonDefaults.buttonColors(
                        containerColor = HouseKeeprWearColors.FoodEmerald,
                        contentColor = HouseKeeprWearColors.FoodOnEmerald,
                    ),
                ) {
                    Text("Done")
                }
            }
        }
        return
    }

    val elapsed = active.elapsedSeconds(nowMs)
    val durationFormatted = "%02d:%02d".format(elapsed / 60, elapsed % 60)
    val volumeFormatted = "${active.totalVolumeKg.toInt()} kg"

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
                    text = active.workoutName,
                    style = MaterialTheme.typography.labelMedium,
                    color = HouseKeeprWearColors.OpenGymPrimary,
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )

                Text(
                    text = durationFormatted,
                    style = MaterialTheme.typography.numeralMedium.tabular(),
                    color = MaterialTheme.colorScheme.onSurface,
                )

                Row(
                    horizontalArrangement = Arrangement.spacedBy(10.dp),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    Text(
                        text = "${active.completedSetsCount}/${active.totalSetsCount} sets",
                        style = MaterialTheme.typography.labelSmall.tabular(),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                    Text(
                        text = volumeFormatted,
                        style = MaterialTheme.typography.labelSmall.tabular(),
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                    )
                }

                Spacer(modifier = Modifier.height(6.dp))

                FilledTonalButton(
                    onClick = { repository.togglePauseWorkout() },
                    modifier = Modifier.fillMaxWidth(0.85f),
                    icon = {
                        Icon(
                            imageVector = if (active.isPaused) Icons.Rounded.PlayArrow else Icons.Rounded.Pause,
                            contentDescription = if (active.isPaused) "Resume" else "Pause",
                        )
                    },
                    label = {
                        Text(if (active.isPaused) "Resume" else "Pause")
                    },
                )
            }

            EdgeButton(
                onClick = {
                    finishedSnapshot = Triple(
                        active.workoutName,
                        durationFormatted,
                        "${active.completedSetsCount}/${active.totalSetsCount} sets · $volumeFormatted",
                    )
                    repository.finishWorkout()
                },
                modifier = Modifier.align(Alignment.BottomCenter),
                buttonSize = EdgeButtonSize.Small,
                colors = ButtonDefaults.buttonColors(
                    containerColor = HouseKeeprWearColors.ErrorContainer,
                    contentColor = HouseKeeprWearColors.OnErrorContainer,
                ),
            ) {
                Text("Finish")
            }
        }
    }
}
