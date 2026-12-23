package com.kianhamidi.housekeepr

import android.appwidget.AppWidgetManager
import android.content.Context
import android.content.Intent
import android.graphics.Paint
import android.text.TextPaint
import android.util.Log
import android.util.TypedValue
import android.view.View
import android.widget.RemoteViews
import android.widget.RemoteViewsService
import com.google.gson.Gson
import com.google.gson.reflect.TypeToken

/**
 * Data class for a grocery item in the widget.
 */
data class WidgetGroceryItem(
    val id: String,
    val name: String,
    val quantity: Double = 1.0,
    val unit: String? = null,
    val checked: Boolean = false,
    val createdAt: String? = null,
    val checkedAt: String? = null
)

/**
 * Formats quantity + optional unit for compact widget badges.
 * Returns null when unit is empty and quantity <= 1.
 */
internal fun formatWidgetQuantity(quantity: Double, unit: String?): String? {
    val cleanUnit = unit?.trim().orEmpty()
    if (cleanUnit.isEmpty() && quantity <= 1.0) return null
    val qtyText = if (quantity % 1.0 == 0.0) {
        quantity.toInt().toString()
    } else {
        quantity.toBigDecimal().stripTrailingZeros().toPlainString()
    }
    return if (cleanUnit.isNotEmpty()) "$qtyText $cleanUnit" else qtyText
}

/**
 * Factory that provides data for each row in the shopping list widget's ListView.
 * Reads items from SharedPreferences (written by Flutter via home_widget),
 * sorts unchecked first then checked, each group sorted by checkedAt then createdAt.
 */
class ShoppingListRemoteViewsFactory(
    private val context: Context,
    private val intent: Intent? = null
) : RemoteViewsService.RemoteViewsFactory {

    companion object {
        private const val TAG = "ShoppingListRVFactory"
        private const val VIEW_TYPE_HEADER = 0
        private const val VIEW_TYPE_ITEM = 1
        private const val HEADER_STABLE_ID = 0L
    }

    private val lock = Any()
    private var items: List<WidgetGroceryItem> = emptyList()
    private var uncheckedCount: Int = 0
    private var showItemCount: Boolean = true
    private val gson = Gson()
    private val itemType = object : TypeToken<List<WidgetGroceryItem>>() {}.type

    // Unique non-colliding ID mapping to prevent flickering
    private val idMap = mutableMapOf<String, Long>()
    private var nextId = 1L

    private val appWidgetId: Int
        get() = intent?.getIntExtra(
            AppWidgetManager.EXTRA_APPWIDGET_ID,
            AppWidgetManager.INVALID_APPWIDGET_ID
        ) ?: AppWidgetManager.INVALID_APPWIDGET_ID

    private val namePaint: TextPaint
        get() = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize = TypedValue.applyDimension(
                TypedValue.COMPLEX_UNIT_SP,
                14f,
                context.resources.displayMetrics
            )
        }

    private val badgePaint: TextPaint
        get() = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize = TypedValue.applyDimension(
                TypedValue.COMPLEX_UNIT_SP,
                12f,
                context.resources.displayMetrics
            )
        }

    /** Normal text color, theme-aware. */
    private val normalTextColor: Int
        get() = WidgetThemeHelper.resolve(context).onSurface

    /** Checked/lighter text color, theme-aware. */
    private val checkedTextColor: Int
        get() {
            val base = WidgetThemeHelper.resolve(context).onSurfaceVariant
            return (base and 0x00FFFFFF) or (0x80 shl 24)
        }

    override fun onCreate() {
        loadData()
    }

    override fun onDataSetChanged() {
        loadData()
        val activeIds = synchronized(lock) { items.mapTo(mutableSetOf()) { it.id } }
        synchronized(idMap) {
            idMap.keys.retainAll(activeIds)
        }
    }

    private fun loadData() {
        synchronized(lock) {
            try {
                val prefs = context.getSharedPreferences(
                    "HomeWidgetPreferences", Context.MODE_PRIVATE
                )
                val hideChecked = prefs.getBoolean("shopping_hide_checked_v1", false)
                showItemCount = prefs.getBoolean("shopping_show_item_count_v1", true)
                val json = prefs.getString("shopping_list_data", null)
                if (json != null) {
                    val rawItems: List<WidgetGroceryItem> = gson.fromJson(json, itemType)
                    uncheckedCount = rawItems.count { !it.checked }
                    items = if (hideChecked) {
                        rawItems.filter { !it.checked }
                    } else {
                        rawItems
                    }
                } else {
                    uncheckedCount = 0
                    items = emptyList()
                }
            } catch (e: Exception) {
                Log.e(TAG, "Error loading shopping list widget data from SharedPreferences", e)
                uncheckedCount = 0
                items = emptyList()
            }
        }
    }

    override fun onDestroy() {
        synchronized(lock) {
            items = emptyList()
        }
        synchronized(idMap) {
            idMap.clear()
        }
    }

    override fun getCount(): Int {
        synchronized(lock) {
            // Position 0 is always the scrolling header row
            return 1 + items.size
        }
    }

    override fun getViewAt(position: Int): RemoteViews {
        val (currentItems, currentUnchecked, currentShowCount) = synchronized(lock) {
            Triple(items, uncheckedCount, showItemCount)
        }

        if (position == 0) {
            return buildHeaderView(currentItems.isEmpty(), currentUnchecked, currentShowCount)
        }

        val itemIndex = position - 1
        if (itemIndex < 0 || itemIndex >= currentItems.size) {
            val fallbackViews = RemoteViews(context.packageName, R.layout.shopping_list_item)
            fallbackViews.setViewVisibility(R.id.item_root, View.GONE)
            return fallbackViews
        }

        val item = currentItems[itemIndex]
        val views = RemoteViews(context.packageName, R.layout.shopping_list_item)

        // Show hairline divider only between rows (never above first item or below last row)
        views.setViewVisibility(
            R.id.item_top_divider,
            if (itemIndex > 0) View.VISIBLE else View.GONE
        )

        // Adaptive 4-step text + quantity-pill layout
        val density = context.resources.displayMetrics.density
        val rowContentWidthPx = WidgetRowTextLayout.computeAvailableRowWidthPx(
            context = context,
            appWidgetId = appWidgetId,
            density = density
        )
        val rowLayout = WidgetRowTextLayout.resolve(
            name = item.name,
            quantity = item.quantity,
            unit = item.unit,
            rowContentWidthPx = rowContentWidthPx,
            namePaint = namePaint,
            badgePaint = badgePaint,
            density = density
        )

        // Set item name
        views.setTextViewText(R.id.item_name, rowLayout.displayText)
        views.setInt(R.id.item_name, "setMaxLines", rowLayout.maxLines)

        // Apply checked styling: rounded-square checkbox + lighter strikethrough text
        val palette = WidgetThemeHelper.resolve(context)
        if (item.checked) {
            views.setViewVisibility(R.id.item_tick_unchecked, View.GONE)
            views.setViewVisibility(R.id.item_tick_checked, View.VISIBLE)
            WidgetThemeHelper.applyImageTint(views, R.id.item_tick_checked_bg, palette.primary, palette.primaryRes)
            WidgetThemeHelper.applyImageTint(views, R.id.item_tick_checked_icon, palette.onPrimary, palette.onPrimaryRes)
            // Lighter text color for checked items
            views.setTextColor(R.id.item_name, checkedTextColor)
            // Strikethrough via paint flags
            views.setInt(
                R.id.item_name, "setPaintFlags",
                Paint.STRIKE_THRU_TEXT_FLAG or Paint.ANTI_ALIAS_FLAG
            )
        } else {
            views.setViewVisibility(R.id.item_tick_unchecked, View.VISIBLE)
            views.setViewVisibility(R.id.item_tick_checked, View.GONE)
            WidgetThemeHelper.applyImageTint(views, R.id.item_tick_unchecked, palette.onSurfaceVariant, palette.onSurfaceVariantRes)
            // Normal text color
            WidgetThemeHelper.applyTextColor(views, R.id.item_name, normalTextColor, palette.onSurfaceRes)
            // Clear strikethrough
            views.setInt(
                R.id.item_name, "setPaintFlags",
                Paint.ANTI_ALIAS_FLAG
            )
        }

        // Muted tonal quantity pill badge: shown when qty > 1 or unit is retained by adaptive layout
        val qtyText = rowLayout.badgeText
        if (qtyText != null) {
            views.setViewVisibility(R.id.item_quantity_badge, View.VISIBLE)
            views.setTextViewText(R.id.item_quantity_badge, qtyText)
            WidgetThemeHelper.applyTextColor(views, R.id.item_quantity_badge, palette.onSurfaceVariant, palette.onSurfaceVariantRes)
            WidgetThemeHelper.applyRoundedBackground(views, R.id.item_quantity_badge, palette.surfaceContainer)
        } else {
            views.setViewVisibility(R.id.item_quantity_badge, View.GONE)
        }

        // Set up fill-in intent for checkbox click (toggle action)
        val toggleFillInIntent = Intent().apply {
            putExtra(ShoppingListWidget.EXTRA_ITEM_ID, item.id)
            putExtra(ShoppingListWidget.EXTRA_ITEM_CHECKED, item.checked)
        }
        views.setOnClickFillInIntent(R.id.item_checkbox_area, toggleFillInIntent)

        // Set up fill-in intent for content area click (open app action)
        val openAppFillInIntent = Intent().apply {
    putExtra("open_shopping", true) // Ensure MainActivity handles this extra
}
views.setOnClickFillInIntent(R.id.item_content_area, openAppFillInIntent)   

        return views
    }

    private fun buildHeaderView(
        isEmpty: Boolean,
        unchecked: Int,
        shouldShowCount: Boolean
    ): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.shopping_list_header_item)
        val palette = WidgetThemeHelper.resolve(context)
        val metrics = context.resources.displayMetrics
        val density = metrics.density

        val fullTitle = context.getString(R.string.shopping_list)
        val shortTitle = context.getString(R.string.shopping_list_short)

        val minWidthDp = if (appWidgetId != AppWidgetManager.INVALID_APPWIDGET_ID) {
            try {
                val options = AppWidgetManager.getInstance(context).getAppWidgetOptions(appWidgetId)
                val reported = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
                if (reported > 0) reported.toFloat() else 250f
            } catch (_: Exception) {
                250f
            }
        } else {
            250f
        }

        // 14dp start + 12dp end + 8dp gap + 48dp pill button = 82dp
        val availableForFullTitlePx = (minWidthDp - 82f) * density
        val titlePaint = TextPaint(Paint.ANTI_ALIAS_FLAG).apply {
            textSize = TypedValue.applyDimension(TypedValue.COMPLEX_UNIT_SP, 18f, metrics)
            typeface = android.graphics.Typeface.create("sans-serif-medium", android.graphics.Typeface.NORMAL)
        }
        val useWideHeader = titlePaint.measureText(fullTitle) <= availableForFullTitlePx

        views.setTextViewText(R.id.header_title, if (useWideHeader) fullTitle else shortTitle)
        WidgetThemeHelper.applyTextColor(views, R.id.header_title, palette.onSurface, palette.onSurfaceRes)

        if (shouldShowCount && unchecked > 0) {
            val countText = if (unchecked == 1) {
                context.getString(R.string.shopping_count_one)
            } else {
                context.getString(R.string.shopping_count_many, unchecked)
            }
            views.setTextViewText(R.id.header_item_count, countText)
            WidgetThemeHelper.applyTextColor(views, R.id.header_item_count, palette.onSurfaceVariant, palette.onSurfaceVariantRes)
            views.setViewVisibility(R.id.header_item_count, View.VISIBLE)
        } else {
            views.setViewVisibility(R.id.header_item_count, View.GONE)
        }

        if (useWideHeader) {
            views.setViewVisibility(R.id.header_add_button_pill, View.VISIBLE)
            views.setViewVisibility(R.id.header_add_button_circle, View.GONE)
            WidgetThemeHelper.applyRoundedBackground(views, R.id.header_add_button_pill, palette.primary, palette.primaryRes)
            WidgetThemeHelper.applyImageTint(views, R.id.header_add_icon_pill, palette.onPrimary, palette.onPrimaryRes)
        } else {
            views.setViewVisibility(R.id.header_add_button_pill, View.GONE)
            views.setViewVisibility(R.id.header_add_button_circle, View.VISIBLE)
            WidgetThemeHelper.applyRoundedBackground(views, R.id.header_add_button_circle, palette.primary, palette.primaryRes)
            WidgetThemeHelper.applyImageTint(views, R.id.header_add_icon_circle, palette.onPrimary, palette.onPrimaryRes)
        }

        views.setViewVisibility(R.id.header_empty_text, if (isEmpty) View.VISIBLE else View.GONE)
        if (isEmpty) {
            WidgetThemeHelper.applyTextColor(views, R.id.header_empty_text, palette.onSurfaceVariant, palette.onSurfaceVariantRes)
        }

        val openShoppingFillIn = Intent().apply {
            putExtra("open_shopping", true)
        }
        val quickAddFillIn = Intent().apply {
            putExtra(ShoppingListWidget.EXTRA_QUICK_ADD, true)
        }
        views.setOnClickFillInIntent(R.id.header_title_area, openShoppingFillIn)
        views.setOnClickFillInIntent(R.id.header_empty_text, openShoppingFillIn)
        views.setOnClickFillInIntent(R.id.header_add_button_pill, quickAddFillIn)
        views.setOnClickFillInIntent(R.id.header_add_button_circle, quickAddFillIn)
        return views
    }

    override fun getLoadingView(): RemoteViews? = null

    override fun getViewTypeCount(): Int = 2

    override fun getItemId(position: Int): Long {
        if (position == 0) return HEADER_STABLE_ID
        val itemIndex = position - 1
        val currentItems = synchronized(lock) { items }
        if (itemIndex < 0 || itemIndex >= currentItems.size) return position.toLong()
        val stringId = currentItems[itemIndex].id
        return synchronized(idMap) {
            idMap.getOrPut(stringId) { nextId++ }
        }
    }

    override fun hasStableIds(): Boolean = true
}
