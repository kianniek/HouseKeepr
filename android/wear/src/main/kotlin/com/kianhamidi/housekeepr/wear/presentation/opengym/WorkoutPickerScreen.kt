package com.kianhamidi.housekeepr.wear.presentation.opengym

import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.padding
import androidx.compose.material.icons.Icons
import androidx.compose.material.icons.rounded.FitnessCenter
import androidx.compose.material.icons.rounded.PlayArrow
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.style.TextAlign
import com.kianhamidi.housekeepr.wear.R
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.wear.compose.foundation.lazy.TransformingLazyColumn
import androidx.wear.compose.foundation.lazy.items
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import androidx.wear.compose.material3.Button
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.EdgeButton
import androidx.wear.compose.material3.EdgeButtonSize
import androidx.wear.compose.material3.FilledTonalButton
import androidx.wear.compose.material3.Icon
import androidx.wear.compose.material3.ListHeader
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.SurfaceTransformation
import androidx.wear.compose.material3.Text
import androidx.wear.compose.material3.lazy.rememberTransformationSpec
import androidx.wear.compose.material3.lazy.transformedHeight
import com.kianhamidi.housekeepr.wear.data.WearRepository
import com.kianhamidi.housekeepr.wear.theme.HouseKeeprWearColors
import com.kianhamidi.housekeepr.wear.theme.tabular

/**
 * S3 — OpenGym Workout Picker Screen.
 * Shows active workout resume banner (if live), Today's / Favorite routines, or empty sync prompt.
 */
@Composable
fun WorkoutPickerScreen(
    repository: WearRepository,
    onStartTemplate: (String) -> Unit,
    onResumeActive: () -> Unit,
    onQuickWorkout: () -> Unit,
) {
    val openGymState by repository.openGymState.collectAsState()
    val listState = rememberTransformingLazyColumnState()
    val transformationSpec = rememberTransformationSpec()

    val active = openGymState.activeWorkout
    val templates = openGymState.templates
    val favoriteTemplates = templates.filter { it.isFavorite }.ifEmpty { templates }

    ScreenScaffold(
        scrollState = listState,
        edgeButton = {
            EdgeButton(
                onClick = {
                    repository.startWorkout(null)
                    onQuickWorkout()
                },
                buttonSize = EdgeButtonSize.Small,
                colors = ButtonDefaults.buttonColors(
                    containerColor = HouseKeeprWearColors.OpenGymContainer,
                    contentColor = HouseKeeprWearColors.OpenGymOnContainer,
                ),
            ) {
                Text(
                    text = "Quick Workout",
                    maxLines = 1,
                    overflow = TextOverflow.Ellipsis,
                )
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
                        text = stringResource(R.string.opengym_module_name),
                        color = HouseKeeprWearColors.OpenGymPrimary,
                    )
                }
            }

            if (active != null) {
                item {
                    val elapsedMin = active.elapsedSeconds() / 60
                    val elapsedSec = active.elapsedSeconds() % 60
                    Button(
                        onClick = onResumeActive,
                        modifier = Modifier
                            .fillMaxWidth()
                            .transformedHeight(this, transformationSpec),
                        transformation = SurfaceTransformation(transformationSpec),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = HouseKeeprWearColors.FoodEmerald,
                            contentColor = HouseKeeprWearColors.FoodOnEmerald,
                        ),
                        icon = {
                            Icon(
                                imageVector = Icons.Rounded.PlayArrow,
                                contentDescription = "Resume",
                            )
                        },
                        label = {
                            Text(
                                text = "Resume · ${active.workoutName}",
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        },
                        secondaryLabel = {
                            Text(
                                text = "%02d:%02d · %d/%d sets".format(
                                    elapsedMin,
                                    elapsedSec,
                                    active.completedSetsCount,
                                    active.totalSetsCount,
                                ),
                                style = MaterialTheme.typography.labelSmall.tabular(),
                                maxLines = 1,
                            )
                        },
                    )
                }
            } else if (favoriteTemplates.isNotEmpty()) {
                val hero = favoriteTemplates.first()
                item {
                    Button(
                        onClick = {
                            repository.startWorkout(hero.id)
                            onStartTemplate(hero.id)
                        },
                        modifier = Modifier
                            .fillMaxWidth()
                            .transformedHeight(this, transformationSpec),
                        transformation = SurfaceTransformation(transformationSpec),
                        colors = ButtonDefaults.buttonColors(
                            containerColor = HouseKeeprWearColors.OpenGymContainer,
                            contentColor = HouseKeeprWearColors.OpenGymOnContainer,
                        ),
                        icon = {
                            Icon(
                                imageVector = Icons.Rounded.FitnessCenter,
                                contentDescription = "Start routine",
                            )
                        },
                        label = {
                            Text(
                                text = hero.name,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        },
                        secondaryLabel = {
                            Text(
                                text = "${hero.exerciseCount} exercises · ~${hero.estimatedMinutes}m",
                                style = MaterialTheme.typography.labelSmall.tabular(),
                                maxLines = 1,
                            )
                        },
                    )
                }
            }

            val remaining = if (active == null && favoriteTemplates.isNotEmpty()) {
                templates.filterNot { it.id == favoriteTemplates.first().id }
            } else {
                templates
            }

            if (remaining.isNotEmpty()) {
                item {
                    ListHeader(
                        modifier = Modifier.transformedHeight(this, transformationSpec),
                        transformation = SurfaceTransformation(transformationSpec),
                    ) {
                        Text(
                            text = "Routines",
                            style = MaterialTheme.typography.labelMedium,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                        )
                    }
                }
                items(remaining, key = { it.id }) { template ->
                    FilledTonalButton(
                        onClick = {
                            repository.startWorkout(template.id)
                            onStartTemplate(template.id)
                        },
                        modifier = Modifier
                            .fillMaxWidth()
                            .transformedHeight(this, transformationSpec),
                        transformation = SurfaceTransformation(transformationSpec),
                        label = {
                            Text(
                                text = template.name,
                                maxLines = 1,
                                overflow = TextOverflow.Ellipsis,
                            )
                        },
                        secondaryLabel = {
                            Text(
                                text = "${template.exerciseCount} ex · ~${template.estimatedMinutes}m",
                                style = MaterialTheme.typography.labelSmall.tabular(),
                                maxLines = 1,
                            )
                        },
                    )
                }
            } else if (templates.isEmpty() && active == null) {
                item {
                    Column(
                        modifier = Modifier
                            .fillMaxWidth()
                            .padding(horizontal = 12.dp, vertical = 12.dp),
                        horizontalAlignment = Alignment.CenterHorizontally,
                        verticalArrangement = Arrangement.spacedBy(4.dp),
                    ) {
                        Text(
                            text = "No routines yet",
                            style = MaterialTheme.typography.titleSmall,
                            color = MaterialTheme.colorScheme.onSurface,
                            textAlign = TextAlign.Center,
                        )
                        Text(
                            text = "Sync routines from phone or start a Quick Workout",
                            style = MaterialTheme.typography.bodySmall,
                            color = MaterialTheme.colorScheme.onSurfaceVariant,
                            textAlign = TextAlign.Center,
                        )
                    }
                }
            }
        }
    }
}
