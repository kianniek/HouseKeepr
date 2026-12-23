package com.kianhamidi.housekeepr

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.util.SizeF
import android.widget.RemoteViews
import com.google.gson.Gson
import com.google.gson.reflect.TypeToken

/**
 * Shopping list widget showing a flat list of grocery items with tickmark checkboxes.
 * Supports one-tap toggle on checkbox to check/uncheck items.
 * Clicking empty space, header, or item name opens the shopping list page in the app.
 * Coalesces rapid refresh requests to the latest update.
 * Supports responsive layouts matching 1x1, 1xn, nx1, or full configurations dynamically.
 */
open class ShoppingListWidget : AppWidgetProvider() {

    companion object {
        const val ACTION_TOGGLE_ITEM = "com.kianhamidi.housekeepr.ACTION_TOGGLE_ITEM"
        const val EXTRA_ITEM_ID = "extra_item_id"
        const val EXTRA_ITEM_CHECKED = "extra_item_checked"

        // Coalesce guard: minimum interval between widget updates (ms)
        private const val COALESCE_INTERVAL_MS = 250L
        private var lastUpdateTime = 0L
        private val handler = Handler(Looper.getMainLooper())
        private var pendingUpdateRunnable: Runnable? = null

        /**
         * Trigger a coalesced widget update from anywhere (e.g. after toggling an item).
         * Drops intermediate requests and only applies the latest within the window.
         */
        fun requestUpdate(context: Context) {
            val appContext = context.applicationContext
            val now = System.currentTimeMillis()
            val elapsed = now - lastUpdateTime

            // Cancel any pending update
            pendingUpdateRunnable?.let { handler.removeCallbacks(it) }

            val runnable = Runnable {
                lastUpdateTime = System.currentTimeMillis()
                val manager = AppWidgetManager.getInstance(appContext)
                val ids = manager.getAppWidgetIds(
                    ComponentName(appContext, ShoppingListWidget::class.java)
                )
                // Notify the factory to reload data
                manager.notifyAppWidgetViewDataChanged(ids, R.id.widget_list)
                // Also update the chrome (empty state, title, etc.)
                for (id in ids) {
                    updateAppWidget(appContext, manager, id)
                }
                WidgetPreviewHelper.updateShoppingListPreview(appContext)
            }

            if (elapsed < COALESCE_INTERVAL_MS) {
                // Schedule for later (coalesce)
                pendingUpdateRunnable = runnable
                handler.postDelayed(runnable, COALESCE_INTERVAL_MS - elapsed)
            } else {
                // Run immediately
                pendingUpdateRunnable = null
                runnable.run()
            }
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray
    ) {
        // Notify the factory to reload data in the list
        appWidgetManager.notifyAppWidgetViewDataChanged(appWidgetIds, R.id.widget_list)

        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }
        WidgetPreviewHelper.updateShoppingListPreview(context)
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle
    ) {
        updateAppWidget(context, appWidgetManager, appWidgetId)
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)

        when (intent.action) {
            ACTION_TOGGLE_ITEM -> {
                val itemId = intent.getStringExtra(EXTRA_ITEM_ID)
                if (itemId != null) {
                    val wasChecked = intent.getBooleanExtra(EXTRA_ITEM_CHECKED, false)

                    // Toggle the item in SharedPreferences directly for immediate feedback
                    toggleItemInPrefs(context, itemId, wasChecked)

                    // Request a coalesced widget update
                    requestUpdate(context)

                    // Notify Flutter of the toggle via pending toggles queue
                    notifyFlutterOfToggle(context, itemId)
                } else if (intent.getBooleanExtra("open_shopping", false)) {
                    // Open MainActivity when tapping item_content_area in ListView
                    val launchIntent = Intent(context, MainActivity::class.java).apply {
                        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP
                        putExtra("open_shopping", true)
                    }
                    context.startActivity(launchIntent)
                }
            }
        }
    }

    override fun onEnabled(context: Context) {
        // First widget placed
    }

    override fun onDisabled(context: Context) {
        // Last widget removed
    }

    /**
     * Toggle an item's checked state directly in SharedPreferences for instant widget feedback.
     */
    private fun toggleItemInPrefs(context: Context, itemId: String, wasChecked: Boolean) {
        try {
            val prefs = context.getSharedPreferences(
                "HomeWidgetPreferences", Context.MODE_PRIVATE
            )
            val json = prefs.getString("shopping_list_data", null) ?: return
            val gson = Gson()
            val type = object : TypeToken<List<MutableMap<String, Any>>>() {}.type
            val items: List<MutableMap<String, Any>> = gson.fromJson(json, type)

            for (item in items) {
                if (item["id"] == itemId) {
                    item["checked"] = !wasChecked
                    if (!wasChecked) {
                        // Was unchecked, now checking — set checkedAt
                        item["checkedAt"] = java.time.Instant.now().toString()
                    } else {
                        // Was checked, now unchecking — clear checkedAt
                        item.remove("checkedAt")
                    }
                    break
                }
            }

            prefs.edit().putString("shopping_list_data", gson.toJson(items)).apply()
        } catch (e: Exception) {
            // Gracefully ignore; Flutter handles structural synchronization
        }
    }

    /**
     * Send an intent to Flutter (via pending toggles queue)
     * so the GroceryRepository can be updated.
     */
    private fun notifyFlutterOfToggle(context: Context, itemId: String) {
        // Store the toggle request for Flutter to pick up on next resume
        val prefs = context.getSharedPreferences(
            "HomeWidgetPreferences", Context.MODE_PRIVATE
        )
        // Append to a pending-toggles list
        val existing = prefs.getString("pending_toggles", "") ?: ""
        val updated = if (existing.isNotEmpty()) "$existing,$itemId" else itemId
        prefs.edit().putString("pending_toggles", updated).apply()
    }
}

internal fun updateAppWidget(
    context: Context,
    appWidgetManager: AppWidgetManager,
    appWidgetId: Int
) {
    val options = appWidgetManager.getAppWidgetOptions(appWidgetId)
    val minWidth = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
    val minHeight = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)

    // https://developer.android.com/develop/ui/views/appwidgets/layouts
    val isWidth1 = minWidth < 102
    val isHeight1 = minHeight < 102

    // Load data once for all layout permutations
    val prefs = context.getSharedPreferences("HomeWidgetPreferences", Context.MODE_PRIVATE)
    val json = prefs.getString("shopping_list_data", null)
    val hideChecked = prefs.getBoolean("shopping_hide_checked_v1", false)
    val showItemCount = prefs.getBoolean("shopping_show_item_count_v1", true)

    var totalItemsCount = 0
    var uncheckedItemsCount = 0
    val allDoneLabel = context.getString(R.string.shopping_all_done)
    var nextUncheckedItemId: String? = null
    var nextUncheckedItemName: String? = null
    var nextUncheckedItemQuantity = 1.0
    var nextUncheckedItemUnit: String? = null

    try {
        if (json != null) {
            val type = object : TypeToken<List<Map<String, Any>>>() {}.type
            val rawList: List<Map<String, Any>>? = Gson().fromJson(json, type)
            totalItemsCount = rawList?.size ?: 0
            uncheckedItemsCount = rawList?.count { (it["checked"] as? Boolean) == false } ?: 0

            val nextUnchecked = rawList?.firstOrNull {
                (it["checked"] as? Boolean) == false
            }
            nextUncheckedItemId = nextUnchecked?.get("id") as? String
            nextUncheckedItemName = nextUnchecked?.get("name") as? String
            nextUncheckedItemQuantity = (nextUnchecked?.get("quantity") as? Number)?.toDouble() ?: 1.0
            nextUncheckedItemUnit = nextUnchecked?.get("unit") as? String
        }
    } catch (e: Exception) {
        // Fallback safely retains defaults
    }

    val badgeCount = if (hideChecked) uncheckedItemsCount else totalItemsCount
    val palette = WidgetThemeHelper.resolve(context)

    // Build sub-views configurations explicitly to support runtime transitions flawlessly
    val views1x1 = RemoteViews(context.packageName, R.layout.widget_1x1).apply {
        WidgetThemeHelper.applyRoundedBackground(this, R.id.widget_container, palette.surface, palette.surfaceRes)
        WidgetThemeHelper.applyTextColor(this, R.id.item_count, palette.primary, palette.primaryRes)
        setTextViewText(R.id.item_count, badgeCount.toString())
        setViewVisibility(
            R.id.item_count,
            if (showItemCount) android.view.View.VISIBLE else android.view.View.GONE
        )
    }

    val views1xn = RemoteViews(context.packageName, R.layout.widget_1xn).apply {
        WidgetThemeHelper.applyRoundedBackground(this, R.id.widget_container, palette.surface, palette.surfaceRes)
        WidgetThemeHelper.applyTextColor(this, R.id.item_count, palette.primary, palette.primaryRes)
        setTextViewText(R.id.item_count, badgeCount.toString())
        setViewVisibility(
            R.id.item_count,
            if (showItemCount) android.view.View.VISIBLE else android.view.View.GONE
        )
    }

    val viewsNx1 = RemoteViews(context.packageName, R.layout.widget_nx1).apply {
        WidgetThemeHelper.applyRoundedBackground(this, R.id.widget_container_1, palette.surface, palette.surfaceRes)
        setInt(R.id.widget_container_2, "setBackgroundColor", Color.TRANSPARENT)
        WidgetThemeHelper.applyTextColor(this, R.id.next_item_text, palette.onSurface, palette.onSurfaceRes)
        WidgetThemeHelper.applyTextColor(this, R.id.amount_items_left, palette.primary, palette.primaryRes)
        WidgetThemeHelper.applyTextColor(this, R.id.widget_empty_text, palette.onSurfaceVariant, palette.onSurfaceVariantRes)
        setTextViewText(R.id.widget_empty_text, context.getString(R.string.no_items))

        when {
            totalItemsCount == 0 -> {
                setViewVisibility(R.id.amount_items_left, android.view.View.GONE)
                setViewVisibility(R.id.widget_empty_text, android.view.View.VISIBLE)
                setViewVisibility(R.id.next_item_text, android.view.View.GONE)
                setViewVisibility(R.id.item_checkbox_area, android.view.View.GONE)
                setViewVisibility(R.id.item_quantity_badge, android.view.View.GONE)
                setOnClickPendingIntent(R.id.item_checkbox_area, null)
            }
            nextUncheckedItemId == null -> {
                setViewVisibility(R.id.amount_items_left, android.view.View.GONE)
                setViewVisibility(R.id.widget_empty_text, android.view.View.GONE)
                setTextViewText(R.id.next_item_text, allDoneLabel)
                setViewVisibility(R.id.next_item_text, android.view.View.VISIBLE)
                setViewVisibility(R.id.item_checkbox_area, android.view.View.VISIBLE)
                setImageViewResource(R.id.item_tick, R.drawable.ic_checkbox_checked)
                WidgetThemeHelper.applyImageTint(this, R.id.item_tick, palette.primary, palette.primaryRes)
                setViewVisibility(R.id.item_quantity_badge, android.view.View.GONE)
                setOnClickPendingIntent(R.id.item_checkbox_area, null)
            }
            else -> {
                val itemsLeftText = if (uncheckedItemsCount == 1) {
                    context.getString(R.string.shopping_one_item_left)
                } else {
                    context.getString(R.string.shopping_items_left, uncheckedItemsCount)
                }
                setTextViewText(R.id.amount_items_left, itemsLeftText)
                setViewVisibility(
                    R.id.amount_items_left,
                    if (showItemCount) android.view.View.VISIBLE else android.view.View.GONE
                )
                setViewVisibility(R.id.widget_empty_text, android.view.View.GONE)
                setTextViewText(R.id.next_item_text, nextUncheckedItemName ?: allDoneLabel)
                setViewVisibility(R.id.next_item_text, android.view.View.VISIBLE)
                setViewVisibility(R.id.item_checkbox_area, android.view.View.VISIBLE)
                setImageViewResource(R.id.item_tick, R.drawable.ic_checkbox_unchecked)
                WidgetThemeHelper.applyImageTint(this, R.id.item_tick, palette.onSurfaceVariant, palette.onSurfaceVariantRes)

                val badgeText = formatWidgetQuantity(nextUncheckedItemQuantity, nextUncheckedItemUnit)
                if (badgeText != null) {
                    setViewVisibility(R.id.item_quantity_badge, android.view.View.VISIBLE)
                    setTextViewText(R.id.item_quantity_badge, badgeText)
                    WidgetThemeHelper.applyTextColor(this, R.id.item_quantity_badge, palette.onPrimary, palette.onPrimaryRes)
                    WidgetThemeHelper.applyRoundedBackground(this, R.id.item_quantity_badge, palette.primary, palette.primaryRes)
                } else {
                    setViewVisibility(R.id.item_quantity_badge, android.view.View.GONE)
                }

                // Create the toggle intent targeted at the specific item ID
                val toggleIntent = Intent(context, ShoppingListWidget::class.java).apply {
                    action = ShoppingListWidget.ACTION_TOGGLE_ITEM
                    putExtra(ShoppingListWidget.EXTRA_ITEM_ID, nextUncheckedItemId)
                    putExtra(ShoppingListWidget.EXTRA_ITEM_CHECKED, false)
                }

                val togglePendingIntent = PendingIntent.getBroadcast(
                    context,
                    appWidgetId * 10 + 2,
                    toggleIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
                )

                // Bind the intent specifically to the checkbox hitbox
                setOnClickPendingIntent(R.id.item_checkbox_area, togglePendingIntent)
            }
        }
    }

    val viewsNormal = RemoteViews(context.packageName, R.layout.shopping_list_widget).apply {
        WidgetThemeHelper.applyRoundedBackground(this, R.id.widget_container, palette.surface, palette.surfaceRes)
        WidgetThemeHelper.applyTextColor(this, R.id.widget_title, palette.onSurface, palette.onSurfaceRes)
        setTextViewText(R.id.widget_title, context.getString(R.string.shopping_list))
        WidgetThemeHelper.applyTextColor(this, R.id.widget_empty_text, palette.onSurfaceVariant, palette.onSurfaceVariantRes)
        setTextViewText(R.id.widget_empty_text, context.getString(R.string.empty_widget_text))
        val serviceIntent = Intent(context, ShoppingListRemoteViewsService::class.java).apply {
            putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
            data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
        }
        setRemoteAdapter(R.id.widget_list, serviceIntent)
        setEmptyView(R.id.widget_list, R.id.widget_empty_text)

        val templateIntent = Intent(context, ShoppingListWidget::class.java).apply {
            action = ShoppingListWidget.ACTION_TOGGLE_ITEM
        }
        val templatePendingIntent = PendingIntent.getBroadcast(
            context,
            appWidgetId * 10 + 3,
            templateIntent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE
        )
        setPendingIntentTemplate(R.id.widget_list, templatePendingIntent)
    }

    // Assign click action setup to all sub-view variants safely
    val openAppIntent = Intent(context, MainActivity::class.java).apply {
        action = Intent.ACTION_VIEW // Standard practice
        putExtra("open_shopping", true)
        flags = Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP
    }

    val pendingIntent = PendingIntent.getActivity(
        context,
        appWidgetId * 10 + 1,
        openAppIntent,
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
    )

        // 1x1 & 1xN use the container as the main target
    views1x1.setOnClickPendingIntent(R.id.widget_container, pendingIntent)
    views1xn.setOnClickPendingIntent(R.id.widget_container, pendingIntent)

    // Nx1 has specific containers
    viewsNx1.setOnClickPendingIntent(R.id.widget_container_1, pendingIntent)
    viewsNx1.setOnClickPendingIntent(R.id.widget_container_2, pendingIntent)

    // Normal/List view: target the header and empty text only
    viewsNormal.setOnClickPendingIntent(R.id.widget_title, pendingIntent)
    viewsNormal.setOnClickPendingIntent(R.id.widget_empty_text, pendingIntent)

    if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
        val responsive = RemoteViews(
            mapOf(
                SizeF(50f, 50f) to views1x1,
                SizeF(50f, 102f) to views1xn,
                SizeF(102f, 50f) to viewsNx1,
                SizeF(102f, 102f) to viewsNormal,
            )
        )
        appWidgetManager.updateAppWidget(appWidgetId, responsive)
    } else {
        // Select target view configuration safely based on calculated grid cells
        val chosenViews = when {
            isWidth1 && isHeight1 -> views1x1
            isWidth1 && !isHeight1 -> views1xn
            !isWidth1 && isHeight1 -> viewsNx1
            else -> viewsNormal
        }

        appWidgetManager.updateAppWidget(appWidgetId, chosenViews)
    }
}