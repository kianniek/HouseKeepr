package com.kianhamidi.housekeepr.wear.presentation.food

import androidx.compose.foundation.background
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.Spacer
import androidx.compose.foundation.layout.fillMaxHeight
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.layout.width
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.Add
import androidx.compose.material.icons.rounded.CloudOff
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.CircularProgressIndicator
import androidx.wear.compose.material3.EdgeButton
import androidx.wear.compose.material3.EdgeButtonSize
import androidx.wear.compose.material3.Icon
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.ProgressIndicatorDefaults
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.Text
import com.kianhamidi.housekeepr.wear.data.WearRepository
import com.kianhamidi.housekeepr.wear.theme.HouseKeeprWearColors
import com.kianhamidi.housekeepr.wear.theme.tabular
import kotlin.math.abs

/**
 * S10: Food Tracker Daily Calorie & Macro Ring Screen.
 */
@Composable
fun FoodDailyRingScreen(
    repository: WearRepository,
    onQuickLog: () -> Unit,
) {
    val foodState by repository.foodState.collectAsState()
    val syncMeta by repository.syncMeta.collectAsState()

    val isOver = foodState.isOverTarget
    val ringColor = if (isOver) {
        HouseKeeprWearColors.FoodOverTarget
    } else {
        HouseKeeprWearColors.FoodEmerald
    }
    val heroValue = if (isOver) {
        "+${formatNumber(abs(foodState.remainingKcal))}"
    } else {
        formatNumber(foodState.remainingKcal)
    }
    val heroUnit = if (isOver) "kcal over" else "kcal left"

    ScreenScaffold { contentPadding ->
        Box(modifier = Modifier.fillMaxSize()) {
            // Outer bezel calorie progress ring
            CircularProgressIndicator(
                progress = { foodState.goalProgress.coerceIn(0f, 1f) },
                modifier = Modifier
                    .fillMaxSize()
                    .padding(4.dp),
                colors = ProgressIndicatorDefaults.colors(
                    indicatorColor = ringColor,
                    trackColor = HouseKeeprWearColors.SurfaceContainer,
                ),
                strokeWidth = 4.dp,
            )

            // Inner safe-area telemetry
            Column(
                modifier = Modifier
                    .fillMaxSize()
                    .padding(
                        top = contentPadding.calculateTopPadding() + 4.dp,
                        bottom = 48.dp,
                        start = 24.dp,
                        end = 24.dp,
                    ),
                verticalArrangement = Arrangement.Center,
                horizontalAlignment = Alignment.CenterHorizontally,
            ) {
                if (!syncMeta.isPhoneConnected) {
                    Row(
                        verticalAlignment = Alignment.CenterVertically,
                        horizontalArrangement = Arrangement.spacedBy(3.dp),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.CloudOff,
                            contentDescription = "Offline",
                            tint = HouseKeeprWearColors.Error,
                            modifier = Modifier.size(11.dp),
                        )
                        Text(
                            text = "Offline",
                            style = MaterialTheme.typography.labelSmall,
                            color = HouseKeeprWearColors.Error,
                        )
                    }
                }

                // Hero remaining/over kcal
                Row(
                    verticalAlignment = Alignment.Bottom,
                    horizontalArrangement = Arrangement.spacedBy(4.dp),
                ) {
                    Text(
                        text = heroValue,
                        style = MaterialTheme.typography.numeralLarge.tabular(),
                        color = if (foodState.totalKcal == 0) {
                            HouseKeeprWearColors.OnSurface
                        } else {
                            ringColor
                        },
                        maxLines = 1,
                    )
                    Text(
                        text = heroUnit,
                        style = MaterialTheme.typography.labelSmall,
                        color = if (isOver) {
                            HouseKeeprWearColors.FoodOverTarget
                        } else {
                            HouseKeeprWearColors.OnSurfaceVariant
                        },
                        modifier = Modifier.padding(bottom = 5.dp),
                        maxLines = 1,
                    )
                }

                Text(
                    text = "${formatNumber(foodState.totalKcal)} / ${formatNumber(foodState.dailyKcalGoal)} kcal",
                    style = MaterialTheme.typography.labelSmall.tabular(),
                    color = HouseKeeprWearColors.OnSurfaceVariant,
                    maxLines = 1,
                )

                Spacer(modifier = Modifier.height(8.dp))

                // 3-column P / C / F mini progress bars
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.spacedBy(6.dp),
                ) {
                    MacroMiniBar(
                        label = "P",
                        currentGrams = foodState.totalProteinGrams,
                        goalGrams = foodState.proteinGoalGrams,
                        color = HouseKeeprWearColors.FoodProtein,
                        modifier = Modifier.weight(1f),
                    )
                    MacroMiniBar(
                        label = "C",
                        currentGrams = foodState.totalCarbsGrams,
                        goalGrams = foodState.carbsGoalGrams,
                        color = HouseKeeprWearColors.FoodCarbs,
                        modifier = Modifier.weight(1f),
                    )
                    MacroMiniBar(
                        label = "F",
                        currentGrams = foodState.totalFatGrams,
                        goalGrams = foodState.fatGoalGrams,
                        color = HouseKeeprWearColors.FoodFat,
                        modifier = Modifier.weight(1f),
                    )
                }
            }

            EdgeButton(
                onClick = onQuickLog,
                modifier = Modifier.align(Alignment.BottomCenter),
                buttonSize = EdgeButtonSize.Small,
                colors = ButtonDefaults.buttonColors(
                    containerColor = if (isOver) {
                        HouseKeeprWearColors.SurfaceContainerHigh
                    } else {
                        HouseKeeprWearColors.FoodEmerald
                    },
                    contentColor = if (isOver) {
                        HouseKeeprWearColors.OnSurface
                    } else {
                        HouseKeeprWearColors.FoodOnEmerald
                    },
                ),
            ) {
                Icon(
                    imageVector = Icons.Rounded.Add,
                    contentDescription = null,
                    modifier = Modifier.size(16.dp),
                )
                Spacer(modifier = Modifier.width(4.dp))
                Text(text = "Log Food")
            }
        }
    }
}

@Composable
private fun MacroMiniBar(
    label: String,
    currentGrams: Int,
    goalGrams: Int,
    color: Color,
    modifier: Modifier = Modifier,
) {
    val progress = if (goalGrams <= 0) 0f else (currentGrams.toFloat() / goalGrams.toFloat()).coerceIn(0f, 1f)
    Column(
        modifier = modifier,
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.spacedBy(2.dp),
    ) {
        Text(
            text = label,
            style = MaterialTheme.typography.labelSmall,
            color = color,
            maxLines = 1,
        )
        Box(
            modifier = Modifier
                .fillMaxWidth()
                .height(4.dp)
                .clip(RoundedCornerShape(999.dp))
                .background(HouseKeeprWearColors.SurfaceContainerHigh),
        ) {
            Box(
                modifier = Modifier
                    .fillMaxWidth(progress)
                    .fillMaxHeight()
                    .clip(RoundedCornerShape(999.dp))
                    .background(color),
            )
        }
        Text(
            text = "${currentGrams}/${goalGrams}g",
            style = MaterialTheme.typography.labelSmall.tabular(),
            color = HouseKeeprWearColors.OnSurfaceVariant,
            maxLines = 1,
            overflow = TextOverflow.Clip,
        )
    }
}

private fun formatNumber(value: Int): String = "%,d".format(value)
