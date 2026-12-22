package com.kianhamidi.housekeepr

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ClipData
import android.content.ClipboardManager
import android.content.Context
import android.content.Intent
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Color
import android.graphics.DashPathEffect
import android.graphics.Paint
import android.graphics.RectF
import android.graphics.Typeface
import android.os.Build
import android.os.Bundle
import android.util.Log
import android.util.SizeF
import android.widget.RemoteViews
import android.widget.Toast
import kotlin.math.min
import kotlin.math.roundToInt
import kotlin.math.sqrt

/**
 * Debug-only Android AppWidget that renders its active dp dimensions,
 * dashed corner-tangent guide lines at `r` from each edge, the internal
 * safe-area rectangle (`w - 2r` x `h - 2r`), and the system corner radius.
 *
 * Lives under `src/debug/` so it is never compiled into release/profile builds.
 */
class DebugBoundsWidget : AppWidgetProvider() {
    companion object {
        private const val TAG = "DebugBounds"
        private const val ACTION_REFRESH = "com.kianhamidi.housekeepr.ACTION_DEBUG_BOUNDS_REFRESH"
        private const val FALLBACK_RADIUS_DP = 28f
        private const val MAX_BITMAP_PIXELS_PER_VIEW = 120_000f

        private const val COLOR_BG = 0xEE181A20.toInt()
        private const val COLOR_BORDER = 0xFF90CAF9.toInt()
        private const val COLOR_SAFE_FILL = 0x264ADE80
        private const val COLOR_SAFE_STROKE = 0xFF4ADE80.toInt()
        private const val COLOR_GUIDE_LINE = 0xCCFFB74D.toInt()
        private const val COLOR_TEXT_PRIMARY = 0xFFFFFFFF.toInt()
        private const val COLOR_TEXT_CELLS = 0xFF90CAF9.toInt()
        private const val COLOR_TEXT_SAFE = 0xFF86EFAC.toInt()
        private const val COLOR_TEXT_RADIUS = 0xFFFFCC80.toInt()

        internal fun updateAppWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int,
        ) {
            val options = manager.getAppWidgetOptions(appWidgetId)
            val radiusDp = resolveCornerRadiusDp(context)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val sizes = options.getParcelableArrayList<SizeF>(
                    AppWidgetManager.OPTION_APPWIDGET_SIZES,
                )
                if (!sizes.isNullOrEmpty()) {
                    val perViewBudget = (MAX_BITMAP_PIXELS_PER_VIEW * 2f / sizes.size)
                        .coerceAtMost(MAX_BITMAP_PIXELS_PER_VIEW)
                    val viewsBySize = sizes.associateWith { size ->
                        buildViews(
                            context = context,
                            appWidgetId = appWidgetId,
                            widthDp = size.width.coerceAtLeast(1f),
                            heightDp = size.height.coerceAtLeast(1f),
                            radiusDp = radiusDp,
                            pixelBudget = perViewBudget,
                        )
                    }
                    manager.updateAppWidget(appWidgetId, RemoteViews(viewsBySize))
                    return
                }
            }

            val minW = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 180)
                .coerceAtLeast(50)
                .toFloat()
            val maxH = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 180)
                .coerceAtLeast(50)
                .toFloat()
            manager.updateAppWidget(
                appWidgetId,
                buildViews(
                    context = context,
                    appWidgetId = appWidgetId,
                    widthDp = minW,
                    heightDp = maxH,
                    radiusDp = radiusDp,
                    pixelBudget = MAX_BITMAP_PIXELS_PER_VIEW,
                ),
            )
        }

        private fun resolveCornerRadiusDp(context: Context): Float {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                return try {
                    val px = context.resources.getDimension(
                        android.R.dimen.system_app_widget_background_radius,
                    )
                    val density = context.resources.displayMetrics.density.coerceAtLeast(1f)
                    px / density
                } catch (_: Exception) {
                    FALLBACK_RADIUS_DP
                }
            }
            return FALLBACK_RADIUS_DP
        }

        private fun buildViews(
            context: Context,
            appWidgetId: Int,
            widthDp: Float,
            heightDp: Float,
            radiusDp: Float,
            pixelBudget: Float,
        ): RemoteViews {
            val refreshIntent = Intent(context, DebugBoundsWidget::class.java).apply {
                action = ACTION_REFRESH
                putExtra(AppWidgetManager.EXTRA_APPWIDGET_ID, appWidgetId)
            }
            val refreshPendingIntent = PendingIntent.getBroadcast(
                context,
                appWidgetId + 9000,
                refreshIntent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )

            val bitmap = renderOverlayBitmap(
                context = context,
                widthDp = widthDp,
                heightDp = heightDp,
                radiusDp = radiusDp,
                pixelBudget = pixelBudget,
            )

            return RemoteViews(context.packageName, R.layout.debug_bounds_widget).apply {
                setImageViewBitmap(R.id.debug_bounds_canvas, bitmap)
                setOnClickPendingIntent(R.id.debug_bounds_root, refreshPendingIntent)
            }
        }

        private fun renderOverlayBitmap(
            context: Context,
            widthDp: Float,
            heightDp: Float,
            radiusDp: Float,
            pixelBudget: Float,
        ): Bitmap {
            val targetDensity = context.resources.displayMetrics.density.coerceAtLeast(1f)
            val rawPixels = widthDp * heightDp * targetDensity * targetDensity
            val scale = if (rawPixels > pixelBudget) {
                targetDensity * sqrt(pixelBudget / rawPixels)
            } else {
                targetDensity
            }

            val widthPx = (widthDp * scale).roundToInt().coerceAtLeast(64)
            val heightPx = (heightDp * scale).roundToInt().coerceAtLeast(64)
            val clampedRadiusDp = radiusDp.coerceAtMost(min(widthDp, heightDp) / 2f)
            val rPx = clampedRadiusDp * scale

            val bitmap = Bitmap.createBitmap(widthPx, heightPx, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            canvas.drawColor(Color.TRANSPARENT)

            val stroke = (1.5f * scale).coerceAtLeast(1.5f)
            val outerRect = RectF(
                stroke / 2f,
                stroke / 2f,
                widthPx - stroke / 2f,
                heightPx - stroke / 2f,
            )

            // Outer rounded background
            val bgPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = COLOR_BG
                style = Paint.Style.FILL
            }
            canvas.drawRoundRect(outerRect, rPx, rPx, bgPaint)

            // Outer rounded border
            val borderPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = COLOR_BORDER
                style = Paint.Style.STROKE
                strokeWidth = stroke
            }
            canvas.drawRoundRect(outerRect, rPx, rPx, borderPaint)

            // Safe area rectangle (inset strictly by corner radius)
            val safeRect = RectF(rPx, rPx, widthPx - rPx, heightPx - rPx)
            if (safeRect.width() > 0f && safeRect.height() > 0f) {
                val safeFillPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = COLOR_SAFE_FILL
                    style = Paint.Style.FILL
                }
                canvas.drawRect(safeRect, safeFillPaint)

                val safeStrokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                    color = COLOR_SAFE_STROKE
                    style = Paint.Style.STROKE
                    strokeWidth = (1.25f * scale).coerceAtLeast(1f)
                }
                canvas.drawRect(safeRect, safeStrokePaint)
            }

            // Dashed corner-tangent guide lines spanning edge-to-edge at x=r, w-r and y=r, h-r
            val guidePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = COLOR_GUIDE_LINE
                style = Paint.Style.STROKE
                strokeWidth = (1.25f * scale).coerceAtLeast(1f)
                pathEffect = DashPathEffect(
                    floatArrayOf((4f * scale).coerceAtLeast(3f), (3f * scale).coerceAtLeast(2f)),
                    0f,
                )
            }
            if (rPx > 1f) {
                canvas.drawLine(rPx, 0f, rPx, heightPx.toFloat(), guidePaint)
                canvas.drawLine(widthPx - rPx, 0f, widthPx - rPx, heightPx.toFloat(), guidePaint)
                canvas.drawLine(0f, rPx, widthPx.toFloat(), rPx, guidePaint)
                canvas.drawLine(0f, heightPx - rPx, widthPx.toFloat(), heightPx - rPx, guidePaint)
            }

            // Center dimension labels
            val safeW = (widthDp - 2f * clampedRadiusDp).coerceAtLeast(0f)
            val safeH = (heightDp - 2f * clampedRadiusDp).coerceAtLeast(0f)
            val cellsW = estimateCells(widthDp)
            val cellsH = estimateCells(heightDp)

            val cellsLine = "~${cellsW}×${cellsH} cells"
            val sizeLine = "${formatDp(widthDp)}×${formatDp(heightDp)}dp"
            val safeLine = "safe ${formatDp(safeW)}×${formatDp(safeH)}dp"
            val radiusLine = "r=${formatDp(clampedRadiusDp)}dp"

            val usableW = (if (safeRect.width() > widthPx * 0.45f) safeRect.width() else widthPx.toFloat()) - 8f * scale
            val usableH = (if (safeRect.height() > heightPx * 0.40f) safeRect.height() else heightPx.toFloat()) - 6f * scale

            var titleSize = 13f * scale
            var subSize = 10.5f * scale

            val cellsPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = COLOR_TEXT_CELLS
                textAlign = Paint.Align.CENTER
                typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
                textSize = subSize
            }
            val titlePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = COLOR_TEXT_PRIMARY
                textAlign = Paint.Align.CENTER
                typeface = Typeface.create(Typeface.MONOSPACE, Typeface.BOLD)
                textSize = titleSize
            }
            val safeTextPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = COLOR_TEXT_SAFE
                textAlign = Paint.Align.CENTER
                typeface = Typeface.create(Typeface.MONOSPACE, Typeface.NORMAL)
                textSize = subSize
            }
            val radiusTextPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = COLOR_TEXT_RADIUS
                textAlign = Paint.Align.CENTER
                typeface = Typeface.create(Typeface.MONOSPACE, Typeface.NORMAL)
                textSize = subSize
            }

            // Scale text down if needed so labels never clip on compact sizes (e.g., 1x1 / 2x1)
            val widest = maxOf(
                cellsPaint.measureText(cellsLine),
                titlePaint.measureText(sizeLine),
                safeTextPaint.measureText(safeLine),
                radiusTextPaint.measureText(radiusLine),
            )
            if (usableW > 0f && widest > usableW) {
                val factor = (usableW / widest).coerceIn(0.45f, 1f)
                titleSize *= factor
                subSize *= factor
            }
            val lineSpacing = 3f * scale
            val totalHeight = titleSize + subSize * 3f + lineSpacing * 3f
            if (usableH > 0f && totalHeight > usableH) {
                val factor = (usableH / totalHeight).coerceIn(0.45f, 1f)
                titleSize *= factor
                subSize *= factor
            }

            cellsPaint.textSize = subSize
            titlePaint.textSize = titleSize
            safeTextPaint.textSize = subSize
            radiusTextPaint.textSize = subSize

            val cx = widthPx / 2f
            val cy = heightPx / 2f
            val blockHeight = titleSize + subSize * 3f + lineSpacing * 3f
            val startY = cy - blockHeight / 2f

            canvas.drawText(cellsLine, cx, startY + subSize * 0.85f, cellsPaint)
            canvas.drawText(
                sizeLine,
                cx,
                startY + subSize + lineSpacing + titleSize * 0.85f,
                titlePaint,
            )
            canvas.drawText(
                safeLine,
                cx,
                startY + subSize + titleSize + lineSpacing * 2f + subSize * 0.85f,
                safeTextPaint,
            )
            canvas.drawText(
                radiusLine,
                cx,
                startY + subSize * 2f + titleSize + lineSpacing * 3f + subSize * 0.85f,
                radiusTextPaint,
            )

            return bitmap
        }

        private fun estimateCells(dp: Float): Int {
            // Matches Android's standard 70 * N - 30 dp cell formula.
            return ((dp + 30f) / 70f).roundToInt().coerceAtLeast(1)
        }

        private fun formatDp(value: Float): String {
            val rounded = (value * 10f).roundToInt() / 10f
            return if (rounded % 1f == 0f) rounded.roundToInt().toString() else rounded.toString()
        }

        private fun copyBoundsToClipboard(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int,
        ) {
            val options = manager.getAppWidgetOptions(appWidgetId)
            val radiusDp = resolveCornerRadiusDp(context)
            val summary = buildString {
                if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                    val sizes = options.getParcelableArrayList<SizeF>(
                        AppWidgetManager.OPTION_APPWIDGET_SIZES,
                    )
                    if (!sizes.isNullOrEmpty()) {
                        sizes.forEachIndexed { index, size ->
                            if (index > 0) append('\n')
                            val w = size.width.coerceAtLeast(1f)
                            val h = size.height.coerceAtLeast(1f)
                            val r = radiusDp.coerceAtMost(min(w, h) / 2f)
                            val safeW = (w - 2f * r).coerceAtLeast(0f)
                            val safeH = (h - 2f * r).coerceAtLeast(0f)
                            append(
                                "~${estimateCells(w)}×${estimateCells(h)} cells | " +
                                    "${formatDp(w)}×${formatDp(h)}dp | " +
                                    "safe ${formatDp(safeW)}×${formatDp(safeH)}dp | " +
                                    "r=${formatDp(r)}dp",
                            )
                        }
                        return@buildString
                    }
                }
                val w = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH, 180)
                    .coerceAtLeast(50)
                    .toFloat()
                val h = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MAX_HEIGHT, 180)
                    .coerceAtLeast(50)
                    .toFloat()
                val r = radiusDp.coerceAtMost(min(w, h) / 2f)
                val safeW = (w - 2f * r).coerceAtLeast(0f)
                val safeH = (h - 2f * r).coerceAtLeast(0f)
                append(
                    "~${estimateCells(w)}×${estimateCells(h)} cells | " +
                        "${formatDp(w)}×${formatDp(h)}dp | " +
                        "safe ${formatDp(safeW)}×${formatDp(safeH)}dp | " +
                        "r=${formatDp(r)}dp",
                )
            }

            val clipboard = context.getSystemService(Context.CLIPBOARD_SERVICE) as? ClipboardManager
            clipboard?.setPrimaryClip(ClipData.newPlainText("Widget bounds", summary))
            Log.d(TAG, "widgetId=$appWidgetId\n$summary")
            Toast.makeText(context, "Copied:\n$summary", Toast.LENGTH_SHORT).show()
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        appWidgetIds.forEach { updateAppWidget(context, appWidgetManager, it) }
    }

    override fun onAppWidgetOptionsChanged(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetId: Int,
        newOptions: Bundle,
    ) {
        updateAppWidget(context, appWidgetManager, appWidgetId)
        super.onAppWidgetOptionsChanged(context, appWidgetManager, appWidgetId, newOptions)
    }

    override fun onReceive(context: Context, intent: Intent) {
        super.onReceive(context, intent)
        if (intent.action == ACTION_REFRESH) {
            val manager = AppWidgetManager.getInstance(context)
            val id = intent.getIntExtra(
                AppWidgetManager.EXTRA_APPWIDGET_ID,
                AppWidgetManager.INVALID_APPWIDGET_ID,
            )
            if (id != AppWidgetManager.INVALID_APPWIDGET_ID) {
                updateAppWidget(context, manager, id)
                copyBoundsToClipboard(context, manager, id)
            }
        }
    }
}
