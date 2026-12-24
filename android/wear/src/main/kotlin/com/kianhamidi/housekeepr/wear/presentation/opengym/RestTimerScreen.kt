package com.kianhamidi.housekeepr.wear.presentation.opengym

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
import androidx.compose.runtime.mutableLongStateOf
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
 * S5 — Rest Timer Screen.
 * Full-screen circular countdown ring ticking `restEndsAtMs` with +15s / -15s / Skip and haptic finish.
 */
@Composable
fun RestTimerScreen(
    repository: WearRepository,
    onRestFinished: () -> Unit,
) {
    val openGymState by repository.openGymState.collectAsState()
    val active = openGymState.activeWorkout
    val haptics = LocalHapticFeedback.current
    var nowMs by remember { mutableLongStateOf(System.currentTimeMillis()) }

    val restEndsAtMs = active?.restEndsAtMs
    val totalSeconds = (active?.restTotalSeconds ?: 90).coerceAtLeast(1)
    val remainingSeconds = if (restEndsAtMs != null) {
        ((restEndsAtMs - nowMs).coerceAtLeast(0L) / 1000L).toInt()
    } else {
        0
    }

    LaunchedEffect(restEndsAtMs) {
        if (restEndsAtMs == null) {
            onRestFinished()
            return@LaunchedEffect
        }
        while (System.currentTimeMillis() < restEndsAtMs) {
            nowMs = System.currentTimeMillis()
            delay(250L)
        }
        nowMs = System.currentTimeMillis()
        haptics.performHapticFeedback(HapticFeedbackType.LongPress)
        repository.skipRest()
        onRestFinished()
    }

    val progress = (remainingSeconds.toFloat() / totalSeconds.toFloat()).coerceIn(0f, 1f)
    val mins = remainingSeconds / 60
    val secs = remainingSeconds % 60
    val nextSet = active?.currentSet

    ScreenScaffold { contentPadding ->
        Box(modifier = Modifier.fillMaxSize()) {
            CircularProgressIndicator(
                progress = { progress },
                modifier = Modifier
                    .fillMaxSize()
                    .padding(4.dp),
                startAngle = 270f,
                endAngle = 270f,
                strokeWidth = 5.dp,
                colors = ProgressIndicatorDefaults.colors(
                    indicatorColor = HouseKeeprWearColors.OpenGymPrimary,
                    trackColor = HouseKeeprWearColors.SurfaceContainerHigh,
                ),
            )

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
                Text(
                    text = "REST",
                    style = MaterialTheme.typography.labelSmall,
                    color = HouseKeeprWearColors.OpenGymPrimary,
                )

                Text(
                    text = "%02d:%02d".format(mins, secs),
                    style = MaterialTheme.typography.numeralLarge.tabular(),
                    color = MaterialTheme.colorScheme.onSurface,
                )

                if (nextSet != null) {
                    Text(
                        text = "Next: ${nextSet.exerciseName} · S${nextSet.setNumber}",
                        style = MaterialTheme.typography.labelSmall,
                        color = MaterialTheme.colorScheme.onSurfaceVariant,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                        textAlign = TextAlign.Center,
                    )
                }

                Spacer(modifier = Modifier.height(6.dp))

                Row(horizontalArrangement = Arrangement.spacedBy(8.dp)) {
                    CompactButton(
                        onClick = { repository.addRestSeconds(-15) },
                        colors = ButtonDefaults.filledTonalButtonColors(),
                        label = { Text("-15s", style = MaterialTheme.typography.labelSmall.tabular()) },
                    )
                    CompactButton(
                        onClick = { repository.addRestSeconds(15) },
                        colors = ButtonDefaults.filledTonalButtonColors(),
                        label = { Text("+15s", style = MaterialTheme.typography.labelSmall.tabular()) },
                    )
                }
            }

            EdgeButton(
                onClick = {
                    repository.skipRest()
                    onRestFinished()
                },
                modifier = Modifier.align(Alignment.BottomCenter),
                buttonSize = EdgeButtonSize.Small,
                colors = ButtonDefaults.buttonColors(
                    containerColor = HouseKeeprWearColors.OpenGymContainer,
                    contentColor = HouseKeeprWearColors.OpenGymOnContainer,
                ),
            ) {
                Text("Skip")
            }
        }
    }
}
