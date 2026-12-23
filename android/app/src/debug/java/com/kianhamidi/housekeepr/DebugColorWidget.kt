package com.kianhamidi.housekeepr

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ClipData
import android.content.ClipboardManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.widget.RemoteViews
import android.widget.Toast

/**
 * Debug-only scrolling widget that shows all resolved `WidgetThemePalette`
 * tokens, `widget_dynamic_*` color resources, and Material You system colors
 * so it's easy to visually pick the right swatch.
 *
 * Lives under `src/debug/` so it is never compiled into release/profile builds.
 */
class DebugColorWidget : AppWidgetProvider() {
    companion object {
        const val ACTION_REFRESH = "com.kianhamidi.housekeepr.ACTION_DEBUG_COLOR_REFRESH"
        const val ACTION_COPY = "com.kianhamidi.housekeepr.ACTION_DEBUG_COLOR_COPY"
        const val EXTRA_SWATCH_NAME = "swatch_name"
        const val EXTRA_SWATCH_HEX = "swatch_hex"

        internal fun updateAppWidget(
            context: Context,
            appWidgetManager: AppWidgetManager,
            appWidgetId: Int,
        ) {
            val palette = WidgetThemeHelper.resolve(context)
            val modeLabel = if (palette.isDark) "Dark" else "Light"

            val views = RemoteViews(context.packageName, R.layout.debug_color_widget).apply {
                WidgetThemeHelper.applyRoundedBackground(this, R.id.debug_color_root, palette.surface, palette.surfaceRes)
                WidgetThemeHelper.applyTextColor(this, R.id.debug_color_title, palette.onSurface, palette.onSurfaceRes)
                setTextViewText(R.id.debug_color_title, "Debug Colors · $modeLabel")
                WidgetThemeHelper.applyTextColor(this, R.id.debug_color_subtitle, palette.onSurfaceVariant, palette.onSurfaceVariantRes)
                WidgetThemeHelper.applyRoundedBackground(this, R.id.debug_color_refresh_badge, palette.primaryContainer, palette.primaryContainerRes)
                WidgetThemeHelper.applyTextColor(this, R.id.debug_color_refresh_badge, palette.onPrimaryContainer, palette.onPrimaryContainerRes)

                val refreshIntent = Intent(context, DebugColorWidget::class.java).apply {
                    action = ACTION_REFRESH
                    putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                }
                val refreshPending = PendingIntent.getBroadcast(
                    context,
                    appWidgetId * 10 + 1,
                    refreshIntent,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
                setOnClickPendingIntent(R.id.debug_color_header, refreshPending)

                val serviceIntent = Intent(context, DebugColorRemoteViewsService::class.java).apply {
                    putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
                    data = Uri.parse(toUri(Intent.URI_INTENT_SCHEME))
                }
                setRemoteAdapter(R.id.debug_color_list, serviceIntent)

                val copyTemplate = Intent(context, DebugColorWidget::class.java).apply {
                    action = ACTION_COPY
                }
                val copyPending = PendingIntent.getBroadcast(
                    context,
                    appWidgetId * 10 + 2,
                    copyTemplate,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_MUTABLE,
                )
                setPendingIntentTemplate(R.id.debug_color_list, copyPending)
            }

            appWidgetManager.updateAppWidget(appWidgetId, views)
            appWidgetManager.notifyAppWidgetViewDataChanged(appWidgetId, R.id.debug_color_list)
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        for (appWidgetId in appWidgetIds) {
            updateAppWidget(context, appWidgetManager, appWidgetId)
        }
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        when (intent.action) {
            ACTION_REFRESH -> {
                val manager = AppWidgetManager.getInstance(context)
                val ids = manager.getAppWidgetIds(
                    ComponentName(context, DebugColorWidget::class.java)
                )
                for (id in ids) {
                    updateAppWidget(context, manager, id)
                }
                Toast.makeText(context, "Refreshed color swatches", Toast.LENGTH_SHORT).show()
            }
            ACTION_COPY -> {
                val name = intent.getStringExtra(EXTRA_SWATCH_NAME) ?: return
                val hex = intent.getStringExtra(EXTRA_SWATCH_HEX).orEmpty()
                val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
                clipboard?.setPrimaryClip(ClipData.newPlainText("Color swatch", name))
                Toast.makeText(context, "Copied: $name ($hex)", Toast.LENGTH_SHORT).show()
            }
        }
    }
}
