package com.kianhamidi.housekeepr.wear.presentation.shopping

import androidx.compose.foundation.background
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
import androidx.compose.material.icons.rounded.CheckCircle
import androidx.compose.material.icons.rounded.CloudOff
import androidx.compose.material.icons.rounded.ExpandLess
import androidx.compose.material.icons.rounded.ExpandMore
import androidx.compose.material.icons.rounded.RestaurantMenu
import androidx.compose.runtime.Composable
import androidx.compose.runtime.collectAsState
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.remember
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.hapticfeedback.HapticFeedbackType
import androidx.compose.ui.platform.LocalHapticFeedback
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.text.style.TextDecoration
import androidx.compose.ui.text.style.TextOverflow
import androidx.compose.ui.unit.dp
import androidx.wear.compose.foundation.lazy.TransformingLazyColumn
import androidx.wear.compose.foundation.lazy.items
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.CheckboxButton
import androidx.wear.compose.material3.CheckboxButtonDefaults
import androidx.wear.compose.material3.CompactButton
import androidx.wear.compose.material3.EdgeButton
import androidx.wear.compose.material3.EdgeButtonSize
import androidx.wear.compose.material3.Icon
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.SplitCheckboxButton
import androidx.wear.compose.material3.SurfaceTransformation
import androidx.wear.compose.material3.Text
import androidx.wear.compose.material3.lazy.rememberTransformationSpec
import androidx.wear.compose.material3.lazy.transformedHeight
import com.kianhamidi.housekeepr.wear.data.WearGroceryItem
import com.kianhamidi.housekeepr.wear.data.WearRepository
import com.kianhamidi.housekeepr.wear.theme.HouseKeeprWearColors
import com.kianhamidi.housekeepr.wear.theme.tabular

/**
 * S1: Shopping List Screen — hands-free supermarket aisle checklist.
 */
@Composable
fun ShoppingListScreen(
    repository: WearRepository,
    onQuickAdd: () -> Unit,
    onEditQuantity: (String) -> Unit,
) {
    val shoppingState by repository.shoppingState.collectAsState()
    val syncMeta by repository.syncMeta.collectAsState()
    val haptics = LocalHapticFeedback.current

    var checkedExpanded by remember { mutableStateOf(false) }

    val allItems = shoppingState.items
    val recipes = remember(allItems) { allItems.filter { it.isRecipe } }
    val standaloneUnchecked = remember(allItems) {
        allItems.filter { !it.isRecipe && it.parentRecipeId == null && !it.checked }
    }
    val checkedItems = remember(allItems) {
        allItems.filter { !it.isRecipe && it.checked }
    }
    val activeRecipeGroups = remember(allItems, recipes) {
        recipes.mapNotNull { recipe ->
            val children = allItems.filter { !it.isRecipe && it.parentRecipeId == recipe.id }
            val uncheckedChildren = children.filter { !it.checked }
            if (uncheckedChildren.isEmpty()) null
            else Triple(recipe, children.count { it.checked }, children.size to uncheckedChildren)
        }
    }

    val listState = rememberTransformingLazyColumnState()
    val transformationSpec = rememberTransformationSpec()

    val isAllClear = standaloneUnchecked.isEmpty() && activeRecipeGroups.isEmpty()

    ScreenScaffold(
        scrollState = listState,
        edgeButton = {
            EdgeButton(
                onClick = onQuickAdd,
                buttonSize = EdgeButtonSize.Small,
                colors = ButtonDefaults.buttonColors(
                    containerColor = HouseKeeprWearColors.ShoppingPrimary,
                    contentColor = HouseKeeprWearColors.ShoppingOnPrimary,
                ),
            ) {
                Icon(
                    imageVector = Icons.Rounded.Add,
                    contentDescription = null,
                    modifier = Modifier.size(16.dp),
                )
                Spacer(modifier = Modifier.width(4.dp))
                Text(text = "Add")
            }
        },
    ) { contentPadding ->
        if (isAllClear && checkedItems.isEmpty()) {
            // Empty / All Clear State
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
                        .size(40.dp)
                        .clip(CircleShape)
                        .background(HouseKeeprWearColors.ShoppingContainer),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        imageVector = Icons.Rounded.CheckCircle,
                        contentDescription = null,
                        tint = HouseKeeprWearColors.ShoppingPrimary,
                        modifier = Modifier.size(22.dp),
                    )
                }
                Spacer(modifier = Modifier.height(6.dp))
                Text(
                    text = "List clear",
                    style = MaterialTheme.typography.titleMedium,
                    color = HouseKeeprWearColors.OnSurface,
                    textAlign = TextAlign.Center,
                )
                Text(
                    text = "All items checked",
                    style = MaterialTheme.typography.labelSmall,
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
                    start = 8.dp,
                    end = 8.dp,
                ),
                verticalArrangement = Arrangement.spacedBy(4.dp),
                modifier = Modifier.fillMaxSize(),
            ) {
                // Header count or Offline chip
                item(key = "header_status") {
                    if (!syncMeta.isPhoneConnected) {
                        Row(
                            modifier = Modifier
                                .transformedHeight(this, transformationSpec)
                                .clip(RoundedCornerShape(999.dp))
                                .background(HouseKeeprWearColors.SurfaceContainerHigh)
                                .padding(horizontal = 10.dp, vertical = 4.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.spacedBy(4.dp),
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.CloudOff,
                                contentDescription = "Offline",
                                tint = HouseKeeprWearColors.Error,
                                modifier = Modifier.size(12.dp),
                            )
                            Text(
                                text = "Offline · Syncs later",
                                style = MaterialTheme.typography.labelSmall,
                                color = HouseKeeprWearColors.Error,
                                maxLines = 1,
                            )
                        }
                    } else {
                        Text(
                            text = if (shoppingState.uncheckedCount == 0) {
                                "List clear"
                            } else {
                                "${shoppingState.uncheckedCount} left"
                            },
                            style = MaterialTheme.typography.labelMedium.tabular(),
                            color = HouseKeeprWearColors.ShoppingPrimary,
                            modifier = Modifier
                                .transformedHeight(this, transformationSpec)
                                .padding(vertical = 2.dp),
                        )
                    }
                }

                // Standalone unchecked items
                items(
                    items = standaloneUnchecked,
                    key = { it.id },
                ) { item ->
                    ShoppingItemRow(
                        item = item,
                        indented = false,
                        transformation = SurfaceTransformation(transformationSpec),
                        modifier = Modifier
                            .fillMaxWidth()
                            .transformedHeight(this, transformationSpec),
                        onToggle = {
                            haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            repository.toggleGroceryItem(item.id)
                        },
                        onEditQuantity = { onEditQuantity(item.id) },
                    )
                }

                // Recipe parent chips + indented child ingredients
                activeRecipeGroups.forEach { (recipe, checkedCount, totalAndChildren) ->
                    val (totalCount, uncheckedChildren) = totalAndChildren
                    item(key = "recipe_hdr_${recipe.id}") {
                        Row(
                            modifier = Modifier
                                .fillMaxWidth()
                                .transformedHeight(this, transformationSpec)
                                .padding(top = 4.dp, start = 4.dp, end = 4.dp)
                                .clip(RoundedCornerShape(999.dp))
                                .background(HouseKeeprWearColors.ShoppingContainer)
                                .padding(horizontal = 10.dp, vertical = 4.dp),
                            verticalAlignment = Alignment.CenterVertically,
                            horizontalArrangement = Arrangement.SpaceBetween,
                        ) {
                            Row(
                                verticalAlignment = Alignment.CenterVertically,
                                horizontalArrangement = Arrangement.spacedBy(4.dp),
                                modifier = Modifier.weight(1f),
                            ) {
                                Icon(
                                    imageVector = Icons.Rounded.RestaurantMenu,
                                    contentDescription = null,
                                    tint = HouseKeeprWearColors.ShoppingOnContainer,
                                    modifier = Modifier.size(12.dp),
                                )
                                Text(
                                    text = recipe.name,
                                    style = MaterialTheme.typography.labelSmall,
                                    color = HouseKeeprWearColors.ShoppingOnContainer,
                                    maxLines = 1,
                                    overflow = TextOverflow.Ellipsis,
                                )
                            }
                            Text(
                                text = "$checkedCount/$totalCount",
                                style = MaterialTheme.typography.labelSmall.tabular(),
                                color = HouseKeeprWearColors.ShoppingPrimary,
                            )
                        }
                    }

                    items(
                        items = uncheckedChildren,
                        key = { it.id },
                    ) { child ->
                        ShoppingItemRow(
                            item = child,
                            indented = true,
                            transformation = SurfaceTransformation(transformationSpec),
                            modifier = Modifier
                                .fillMaxWidth()
                                .padding(start = 8.dp)
                                .transformedHeight(this, transformationSpec),
                            onToggle = {
                                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                repository.toggleGroceryItem(child.id)
                            },
                            onEditQuantity = { onEditQuantity(child.id) },
                        )
                    }
                }

                // Collapsible Checked (N) section
                if (checkedItems.isNotEmpty()) {
                    item(key = "checked_toggle") {
                        CompactButton(
                            onClick = { checkedExpanded = !checkedExpanded },
                            modifier = Modifier.transformedHeight(this, transformationSpec),
                            transformation = SurfaceTransformation(transformationSpec),
                            colors = ButtonDefaults.filledTonalButtonColors(
                                containerColor = HouseKeeprWearColors.SurfaceContainerLow,
                                contentColor = HouseKeeprWearColors.Outline,
                            ),
                            icon = {
                                Icon(
                                    imageVector = if (checkedExpanded) {
                                        Icons.Rounded.ExpandLess
                                    } else {
                                        Icons.Rounded.ExpandMore
                                    },
                                    contentDescription = null,
                                    modifier = Modifier.size(14.dp),
                                )
                            },
                            label = {
                                Text(
                                    text = "Checked (${checkedItems.size})",
                                    style = MaterialTheme.typography.labelSmall.tabular(),
                                )
                            },
                        )
                    }

                    if (checkedExpanded) {
                        items(
                            items = checkedItems,
                            key = { "checked_${it.id}" },
                        ) { item ->
                            CheckboxButton(
                                checked = true,
                                onCheckedChange = {
                                    haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                    repository.toggleGroceryItem(item.id)
                                },
                                modifier = Modifier
                                    .fillMaxWidth()
                                    .transformedHeight(this, transformationSpec),
                                transformation = SurfaceTransformation(transformationSpec),
                                colors = CheckboxButtonDefaults.checkboxButtonColors(
                                    checkedContainerColor = HouseKeeprWearColors.SurfaceContainerLow,
                                    checkedContentColor = HouseKeeprWearColors.OnSurfaceVariant,
                                    checkedBoxColor = HouseKeeprWearColors.Outline,
                                    checkedCheckmarkColor = HouseKeeprWearColors.Background,
                                ),
                                label = {
                                    Text(
                                        text = item.name,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                        textDecoration = TextDecoration.LineThrough,
                                    )
                                },
                                secondaryLabel = {
                                    Text(
                                        text = item.quantityLabel(),
                                        maxLines = 1,
                                        style = MaterialTheme.typography.labelSmall.tabular(),
                                    )
                                },
                            )
                        }
                    }
                }
            }
        }
    }
}

@Composable
private fun ShoppingItemRow(
    item: WearGroceryItem,
    indented: Boolean,
    transformation: SurfaceTransformation,
    modifier: Modifier = Modifier,
    onToggle: () -> Unit,
    onEditQuantity: () -> Unit,
) {
    // SplitCheckboxButton lets tapping the main body edit qty (or check) and the checkbox toggle check.
    SplitCheckboxButton(
        checked = item.checked,
        onCheckedChange = { onToggle() },
        toggleContentDescription = "Check ${item.name}",
        onContainerClick = onEditQuantity,
        modifier = modifier,
        transformation = transformation,
        colors = CheckboxButtonDefaults.splitCheckboxButtonColors(
            uncheckedContainerColor = if (indented) {
                HouseKeeprWearColors.SurfaceContainerLow
            } else {
                HouseKeeprWearColors.SurfaceContainer
            },
            uncheckedContentColor = HouseKeeprWearColors.OnSurface,
            uncheckedSecondaryContentColor = HouseKeeprWearColors.ShoppingPrimary,
            uncheckedBoxColor = HouseKeeprWearColors.ShoppingPrimary,
            checkedContainerColor = HouseKeeprWearColors.SurfaceContainerHigh,
            checkedContentColor = HouseKeeprWearColors.OnSurfaceVariant,
            checkedBoxColor = HouseKeeprWearColors.ShoppingPrimary,
            checkedCheckmarkColor = HouseKeeprWearColors.ShoppingOnPrimary,
        ),
        label = {
            Text(
                text = item.name,
                maxLines = 2,
                overflow = TextOverflow.Ellipsis,
            )
        },
        secondaryLabel = {
            Text(
                text = item.quantityLabel(),
                maxLines = 1,
                overflow = TextOverflow.Ellipsis,
                style = MaterialTheme.typography.labelSmall.tabular(),
            )
        },
    )
}
