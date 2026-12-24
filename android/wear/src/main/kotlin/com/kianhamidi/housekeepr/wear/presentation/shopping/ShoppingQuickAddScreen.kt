package com.kianhamidi.housekeepr.wear.presentation.shopping

import android.app.Activity
import android.content.Intent
import android.speech.RecognizerIntent
import androidx.activity.compose.rememberLauncherForActivityResult
import androidx.activity.result.contract.ActivityResultContracts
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
import androidx.compose.material.icons.rounded.Check
import androidx.compose.material.icons.rounded.Mic
import androidx.compose.material.icons.rounded.Remove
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
import androidx.wear.compose.foundation.lazy.TransformingLazyColumn
import androidx.wear.compose.foundation.lazy.rememberTransformingLazyColumnState
import androidx.wear.compose.material3.ButtonDefaults
import androidx.wear.compose.material3.CompactButton
import androidx.wear.compose.material3.EdgeButton
import androidx.wear.compose.material3.EdgeButtonSize
import androidx.wear.compose.material3.FilledTonalIconButton
import androidx.wear.compose.material3.Icon
import androidx.wear.compose.material3.IconButtonDefaults
import androidx.wear.compose.material3.MaterialTheme
import androidx.wear.compose.material3.ScreenScaffold
import androidx.wear.compose.material3.SurfaceTransformation
import androidx.wear.compose.material3.Text
import androidx.wear.compose.material3.lazy.rememberTransformationSpec
import androidx.wear.compose.material3.lazy.transformedHeight
import com.kianhamidi.housekeepr.wear.data.WearRepository
import com.kianhamidi.housekeepr.wear.theme.HouseKeeprWearColors
import com.kianhamidi.housekeepr.wear.theme.tabular
import kotlinx.coroutines.delay

private val QUICK_ADD_STAPLES = listOf(
    "Milk" to "1 L",
    "Eggs" to "12",
    "Bread" to "1",
    "Bananas" to "6",
    "Coffee beans" to "1",
    "Greek yogurt" to "500 g",
)

private val QTY_CYCLE_PRESETS = listOf(1.0, 2.0, 3.0, 5.0, 10.0)

/**
 * S2: Shopping Quick-Add (itemId == null) & Quantity Adjust (itemId != null).
 */
@Composable
fun ShoppingQuickAddScreen(
    repository: WearRepository,
    itemId: String? = null,
    onDone: () -> Unit,
) {
    if (itemId == null) {
        ShoppingQuickAddMode(
            repository = repository,
            onDone = onDone,
        )
    } else {
        ShoppingQuantityAdjustMode(
            repository = repository,
            itemId = itemId,
            onDone = onDone,
        )
    }
}

@Composable
private fun ShoppingQuickAddMode(
    repository: WearRepository,
    onDone: () -> Unit,
) {
    val haptics = LocalHapticFeedback.current
    val listState = rememberTransformingLazyColumnState()
    val transformationSpec = rememberTransformationSpec()
    var addedConfirmation by remember { mutableStateOf<String?>(null) }

    LaunchedEffect(addedConfirmation) {
        if (addedConfirmation != null) {
            delay(850L)
            onDone()
        }
    }

    val voiceLauncher = rememberLauncherForActivityResult(
        contract = ActivityResultContracts.StartActivityForResult(),
    ) { result ->
        if (result.resultCode == Activity.RESULT_OK) {
            val spoken = result.data
                ?.getStringArrayListExtra(RecognizerIntent.EXTRA_RESULTS)
                ?.firstOrNull()
                ?.trim()
            if (!spoken.isNullOrEmpty()) {
                haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                repository.addGroceryItem(name = spoken)
                addedConfirmation = spoken
            }
        }
    }

    ScreenScaffold(scrollState = listState) { contentPadding ->
        if (addedConfirmation != null) {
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
                        .size(44.dp)
                        .clip(CircleShape)
                        .background(HouseKeeprWearColors.ShoppingPrimary),
                    contentAlignment = Alignment.Center,
                ) {
                    Icon(
                        imageVector = Icons.Rounded.Check,
                        contentDescription = null,
                        tint = HouseKeeprWearColors.ShoppingOnPrimary,
                        modifier = Modifier.size(24.dp),
                    )
                }
                Spacer(modifier = Modifier.height(8.dp))
                Text(
                    text = "Added: $addedConfirmation",
                    style = MaterialTheme.typography.titleSmall,
                    color = HouseKeeprWearColors.OnSurface,
                    textAlign = TextAlign.Center,
                    maxLines = 2,
                    overflow = TextOverflow.Ellipsis,
                )
            }
        } else {
            TransformingLazyColumn(
                state = listState,
                contentPadding = PaddingValues(
                    top = contentPadding.calculateTopPadding() + 4.dp,
                    bottom = contentPadding.calculateBottomPadding() + 14.dp,
                    start = 10.dp,
                    end = 10.dp,
                ),
                verticalArrangement = Arrangement.spacedBy(6.dp),
                horizontalAlignment = Alignment.CenterHorizontally,
                modifier = Modifier.fillMaxSize(),
            ) {
                item(key = "voice_mic") {
                    Column(
                        horizontalAlignment = Alignment.CenterHorizontally,
                        modifier = Modifier.transformedHeight(this, transformationSpec),
                    ) {
                        FilledTonalIconButton(
                            onClick = {
                                val intent = Intent(RecognizerIntent.ACTION_RECOGNIZE_SPEECH).apply {
                                    putExtra(
                                        RecognizerIntent.EXTRA_LANGUAGE_MODEL,
                                        RecognizerIntent.LANGUAGE_MODEL_FREE_FORM,
                                    )
                                    putExtra(RecognizerIntent.EXTRA_PROMPT, "Speak grocery item")
                                }
                                runCatching { voiceLauncher.launch(intent) }
                            },
                            modifier = Modifier
                                .size(56.dp)
                                .border(
                                    width = 1.dp,
                                    color = HouseKeeprWearColors.ShoppingPrimary,
                                    shape = CircleShape,
                                ),
                            colors = IconButtonDefaults.filledTonalIconButtonColors(
                                containerColor = HouseKeeprWearColors.ShoppingContainer,
                                contentColor = HouseKeeprWearColors.ShoppingPrimary,
                            ),
                        ) {
                            Icon(
                                imageVector = Icons.Rounded.Mic,
                                contentDescription = "Speak item",
                                modifier = Modifier.size(26.dp),
                            )
                        }
                        Spacer(modifier = Modifier.height(4.dp))
                        Text(
                            text = "Speak item",
                            style = MaterialTheme.typography.labelSmall,
                            color = HouseKeeprWearColors.ShoppingPrimary,
                        )
                    }
                }

                // 2-column staple chips
                val pairs = QUICK_ADD_STAPLES.chunked(2)
                items(count = pairs.size, key = { "staples_$it" }) { rowIdx ->
                    val pair = pairs[rowIdx]
                    Row(
                        modifier = Modifier
                            .fillMaxWidth()
                            .transformedHeight(this, transformationSpec),
                        horizontalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterHorizontally),
                    ) {
                        pair.forEach { (name, defaultQtyUnit) ->
                            CompactButton(
                                onClick = {
                                    haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                                    val parts = defaultQtyUnit.split(" ")
                                    val qty = parts.firstOrNull()?.toDoubleOrNull() ?: 1.0
                                    val unit = parts.getOrNull(1) ?: ""
                                    repository.addGroceryItem(name = name, quantity = qty, unit = unit)
                                    addedConfirmation = name
                                },
                                transformation = SurfaceTransformation(transformationSpec),
                                colors = ButtonDefaults.filledTonalButtonColors(
                                    containerColor = HouseKeeprWearColors.SurfaceContainer,
                                    contentColor = HouseKeeprWearColors.OnSurface,
                                ),
                                label = {
                                    Text(
                                        text = name,
                                        maxLines = 1,
                                        overflow = TextOverflow.Ellipsis,
                                        style = MaterialTheme.typography.labelSmall,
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
private fun ShoppingQuantityAdjustMode(
    repository: WearRepository,
    itemId: String,
    onDone: () -> Unit,
) {
    val shoppingState by repository.shoppingState.collectAsState()
    val item = shoppingState.items.firstOrNull { it.id == itemId }
    val haptics = LocalHapticFeedback.current
    val focusRequester = remember { FocusRequester() }

    var quantity by remember(itemId) {
        mutableDoubleStateOf(item?.quantity ?: 1.0)
    }
    var rotaryAccum by remember { mutableFloatStateOf(0f) }

    LaunchedEffect(Unit) {
        focusRequester.requestFocus()
    }

    fun stepQty(delta: Double) {
        val next = (quantity + delta).coerceIn(1.0, 99.0)
        if (next != quantity) {
            quantity = next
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
                        val threshold = 48f
                        if (rotaryAccum >= threshold) {
                            rotaryAccum = 0f
                            stepQty(1.0)
                        } else if (rotaryAccum <= -threshold) {
                            rotaryAccum = 0f
                            stepQty(-1.0)
                        }
                        true
                    }
                    .focusRequester(focusRequester)
                    .focusable()
                    .padding(
                        top = contentPadding.calculateTopPadding() + 2.dp,
                        bottom = 48.dp,
                        start = 12.dp,
                        end = 12.dp,
                    ),
                horizontalAlignment = Alignment.CenterHorizontally,
                verticalArrangement = Arrangement.SpaceEvenly,
            ) {
                // Item title + unit
                Column(horizontalAlignment = Alignment.CenterHorizontally) {
                    Text(
                        text = item?.name ?: "Item",
                        style = MaterialTheme.typography.titleSmall,
                        color = HouseKeeprWearColors.OnSurface,
                        maxLines = 1,
                        overflow = TextOverflow.Ellipsis,
                    )
                    if (!item?.unit.isNullOrBlank()) {
                        Text(
                            text = "Unit: ${item?.unit}",
                            style = MaterialTheme.typography.labelSmall,
                            color = HouseKeeprWearColors.OnSurfaceVariant,
                        )
                    }
                }

                // Equator - [qty] + stepper
                Row(
                    modifier = Modifier.fillMaxWidth(),
                    horizontalArrangement = Arrangement.SpaceBetween,
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    FilledTonalIconButton(
                        onClick = { stepQty(-1.0) },
                        modifier = Modifier.size(44.dp),
                        colors = IconButtonDefaults.filledTonalIconButtonColors(
                            containerColor = HouseKeeprWearColors.SurfaceContainerHigh,
                            contentColor = HouseKeeprWearColors.OnSurface,
                        ),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Remove,
                            contentDescription = "Decrease quantity",
                            modifier = Modifier.size(20.dp),
                        )
                    }

                    Box(
                        modifier = Modifier
                            .clip(RoundedCornerShape(999.dp))
                            .background(HouseKeeprWearColors.SurfaceContainer)
                            .border(2.dp, HouseKeeprWearColors.ShoppingPrimary, RoundedCornerShape(999.dp))
                            .padding(horizontal = 16.dp, vertical = 6.dp),
                        contentAlignment = Alignment.Center,
                    ) {
                        val qtyText = if (quantity % 1.0 == 0.0) {
                            quantity.toInt().toString()
                        } else {
                            "%.1f".format(quantity)
                        }
                        Text(
                            text = qtyText,
                            style = MaterialTheme.typography.numeralLarge.tabular(),
                            color = HouseKeeprWearColors.ShoppingPrimary,
                        )
                    }

                    FilledTonalIconButton(
                        onClick = { stepQty(1.0) },
                        modifier = Modifier.size(44.dp),
                        colors = IconButtonDefaults.filledTonalIconButtonColors(
                            containerColor = HouseKeeprWearColors.SurfaceContainerHigh,
                            contentColor = HouseKeeprWearColors.OnSurface,
                        ),
                    ) {
                        Icon(
                            imageVector = Icons.Rounded.Add,
                            contentDescription = "Increase quantity",
                            modifier = Modifier.size(20.dp),
                        )
                    }
                }

                // Quick-cycle chips (1, 2, 3, 5, 10)
                Row(
                    horizontalArrangement = Arrangement.spacedBy(4.dp, Alignment.CenterHorizontally),
                    verticalAlignment = Alignment.CenterVertically,
                ) {
                    QTY_CYCLE_PRESETS.forEach { preset ->
                        val selected = quantity == preset
                        CompactButton(
                            onClick = {
                                quantity = preset
                                haptics.performHapticFeedback(HapticFeedbackType.TextHandleMove)
                            },
                            colors = ButtonDefaults.filledTonalButtonColors(
                                containerColor = if (selected) {
                                    HouseKeeprWearColors.ShoppingContainer
                                } else {
                                    HouseKeeprWearColors.SurfaceContainer
                                },
                                contentColor = if (selected) {
                                    HouseKeeprWearColors.ShoppingPrimary
                                } else {
                                    HouseKeeprWearColors.OnSurfaceVariant
                                },
                            ),
                            label = {
                                Text(
                                    text = preset.toInt().toString(),
                                    style = MaterialTheme.typography.labelSmall.tabular(),
                                )
                            },
                        )
                    }
                }
            }

            EdgeButton(
                onClick = {
                    haptics.performHapticFeedback(HapticFeedbackType.LongPress)
                    repository.updateGroceryQuantity(itemId, quantity)
                    onDone()
                },
                modifier = Modifier.align(Alignment.BottomCenter),
                buttonSize = EdgeButtonSize.Small,
                colors = ButtonDefaults.buttonColors(
                    containerColor = HouseKeeprWearColors.ShoppingPrimary,
                    contentColor = HouseKeeprWearColors.ShoppingOnPrimary,
                ),
            ) {
                Icon(
                    imageVector = Icons.Rounded.Check,
                    contentDescription = null,
                    modifier = Modifier.size(16.dp),
                )
                Spacer(modifier = Modifier.width(4.dp))
                Text(text = "Save")
            }
        }
    }
}
