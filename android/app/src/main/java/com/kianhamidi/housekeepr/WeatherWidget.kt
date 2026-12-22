package com.kianhamidi.housekeepr

import android.app.PendingIntent
import android.appwidget.AppWidgetManager
import android.appwidget.AppWidgetProvider
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.res.ColorStateList
import android.graphics.Bitmap
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.RectF
import android.net.Uri
import android.os.Build
import android.os.Bundle
import android.util.SizeF
import android.view.View
import android.widget.RemoteViews
import org.json.JSONArray
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL
import java.text.SimpleDateFormat
import java.util.Calendar
import java.util.Locale
import java.util.concurrent.Executors
import java.util.concurrent.atomic.AtomicBoolean
import kotlin.math.roundToInt

class WeatherWidget : AppWidgetProvider() {
    companion object {
        private const val PREFS = "HomeWidgetPreferences"
        private const val DATA_KEY = "weather_widget_data"
        private const val LOCATION_KEY = "weather_widget_location"
        private const val ACTION_REFRESH = "com.kianhamidi.housekeepr.ACTION_WEATHER_REFRESH"
        private const val STALE_MS = 25L * 60L * 1000L

        private const val DEFAULT_CITY = "Amsterdam"
        private const val DEFAULT_LAT = 52.3676
        private const val DEFAULT_LON = 4.9041

        private val executor = Executors.newSingleThreadExecutor()
        private val fetchInFlight = AtomicBoolean(false)

        private val hourlyPillIds = intArrayOf(
            R.id.hourly_pill_0,
            R.id.hourly_pill_1,
            R.id.hourly_pill_2,
            R.id.hourly_pill_3,
            R.id.hourly_pill_4,
        )
        private val hourlyTimeIds = intArrayOf(
            R.id.hourly_time_0,
            R.id.hourly_time_1,
            R.id.hourly_time_2,
            R.id.hourly_time_3,
            R.id.hourly_time_4,
        )
        private val hourlyIconIds = intArrayOf(
            R.id.hourly_icon_0,
            R.id.hourly_icon_1,
            R.id.hourly_icon_2,
            R.id.hourly_icon_3,
            R.id.hourly_icon_4,
        )
        private val hourlyTempIds = intArrayOf(
            R.id.hourly_temp_0,
            R.id.hourly_temp_1,
            R.id.hourly_temp_2,
            R.id.hourly_temp_3,
            R.id.hourly_temp_4,
        )

        private val dailyRowIds = intArrayOf(
            R.id.daily_row_0,
            R.id.daily_row_1,
            R.id.daily_row_2,
            R.id.daily_row_3,
            R.id.daily_row_4,
        )
        private val dailyDayIds = intArrayOf(
            R.id.daily_day_0,
            R.id.daily_day_1,
            R.id.daily_day_2,
            R.id.daily_day_3,
            R.id.daily_day_4,
        )
        private val dailyIconIds = intArrayOf(
            R.id.daily_icon_0,
            R.id.daily_icon_1,
            R.id.daily_icon_2,
            R.id.daily_icon_3,
            R.id.daily_icon_4,
        )
        private val dailyLowIds = intArrayOf(
            R.id.daily_low_0,
            R.id.daily_low_1,
            R.id.daily_low_2,
            R.id.daily_low_3,
            R.id.daily_low_4,
        )
        private val dailyBarIds = intArrayOf(
            R.id.daily_bar_0,
            R.id.daily_bar_1,
            R.id.daily_bar_2,
            R.id.daily_bar_3,
            R.id.daily_bar_4,
        )
        private val dailyHighIds = intArrayOf(
            R.id.daily_high_0,
            R.id.daily_high_1,
            R.id.daily_high_2,
            R.id.daily_high_3,
            R.id.daily_high_4,
        )
        private val dailyDividerIds = intArrayOf(
            R.id.daily_divider_0,
            R.id.daily_divider_1,
            R.id.daily_divider_2,
            R.id.daily_divider_3,
        )

        fun refresh(context: Context) {
            val manager = AppWidgetManager.getInstance(context)
            val component = ComponentName(context, WeatherWidget::class.java)
            val ids = manager.getAppWidgetIds(component)
            if (ids.isNotEmpty()) {
                ids.forEach { updateAppWidget(context, manager, it) }
            }
            WidgetPreviewHelper.updateWeatherPreview(context)
        }

        internal fun updateAppWidget(
            context: Context,
            manager: AppWidgetManager,
            appWidgetId: Int,
        ) {
            val data = loadWeatherData(context)
            val palette = WidgetThemeHelper.resolve(context)

            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                val responsive = RemoteViews(
                    mapOf(
                        SizeF(180f, 42f) to build2x1Landscape(context, appWidgetId, data, palette),
                        SizeF(110f, 80f) to build2x1(context, appWidgetId, data, palette),
                        SizeF(320f, 80f) to build4x1(context, appWidgetId, data, palette),
                        SizeF(110f, 160f) to build2x2(context, appWidgetId, data, palette),
                        SizeF(250f, 160f) to build3x2(context, appWidgetId, data, palette),
                        SizeF(340f, 160f) to build4x2(context, appWidgetId, data, palette),
                        SizeF(340f, 270f) to build4x3(context, appWidgetId, data, palette),
                        SizeF(340f, 380f) to build4x4(context, appWidgetId, data, palette),
                    ),
                )
                manager.updateAppWidget(appWidgetId, responsive)
            } else {
                val options = manager.getAppWidgetOptions(appWidgetId)
                val minWidth = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_WIDTH)
                val minHeight = options.getInt(AppWidgetManager.OPTION_APPWIDGET_MIN_HEIGHT)
                val views = when {
                    minHeight < 80 -> build2x1Landscape(context, appWidgetId, data, palette)
                    minHeight < 160 && minWidth >= 320 -> build4x1(context, appWidgetId, data, palette)
                    minHeight < 160 -> build2x1(context, appWidgetId, data, palette)
                    minWidth < 250 -> build2x2(context, appWidgetId, data, palette)
                    minWidth < 340 -> build3x2(context, appWidgetId, data, palette)
                    minHeight < 270 -> build4x2(context, appWidgetId, data, palette)
                    minHeight < 380 -> build4x3(context, appWidgetId, data, palette)
                    else -> build4x4(context, appWidgetId, data, palette)
                }
                manager.updateAppWidget(appWidgetId, views)
            }

            maybeFetchInBackground(context, data.updatedAtMs)
        }

        internal fun buildPreviewViews(context: Context): RemoteViews {
            val data = loadWeatherData(context)
            val palette = WidgetThemeHelper.resolve(context)
            return build2x2(context, 0, data, palette)
        }

        private fun openAppIntent(context: Context, appWidgetId: Int): PendingIntent {
            val intent = Intent(Intent.ACTION_VIEW, Uri.parse("housekeepr://weather"))
                .setClass(context, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_SINGLE_TOP)
            return PendingIntent.getActivity(
                context,
                appWidgetId + 4000,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        }

        private fun build2x1Landscape(
            context: Context,
            appWidgetId: Int,
            data: WeatherData,
            palette: WidgetThemePalette,
        ): RemoteViews {
            return RemoteViews(context.packageName, R.layout.weather_widget_2_1_landscape).apply {
                applyRootTheme(this, palette)
                setTextViewText(R.id.weather_temp, formatTemp(data.currentTemp, data.useFahrenheit))
                setTextColor(R.id.weather_temp, palette.onSurface)
                applyCityRow(this, data.city, palette)
                setTextViewText(R.id.weather_condition, conditionLabel(context, data.currentCode))
                setTextColor(R.id.weather_condition, palette.onSurfaceVariant)
                applyCircleBadge(this, data.currentCode, palette)
                setOnClickPendingIntent(R.id.weather_root, openAppIntent(context, appWidgetId))
            }
        }

        private fun build2x1(
            context: Context,
            appWidgetId: Int,
            data: WeatherData,
            palette: WidgetThemePalette,
        ): RemoteViews {
            return RemoteViews(context.packageName, R.layout.weather_widget_2_1).apply {
                applyRootTheme(this, palette)
                setTextViewText(R.id.weather_temp, formatTemp(data.currentTemp, data.useFahrenheit))
                setTextColor(R.id.weather_temp, palette.onSurface)
                setTextViewText(
                    R.id.weather_hilo_compact,
                    "${formatTemp(data.todayHigh, data.useFahrenheit)}/${formatTemp(data.todayLow, data.useFahrenheit)}",
                )
                setTextColor(R.id.weather_hilo_compact, palette.onSurfaceVariant)
                applyCityRow(this, data.city, palette)
                applyCircleBadge(this, data.currentCode, palette)
                setOnClickPendingIntent(R.id.weather_root, openAppIntent(context, appWidgetId))
            }
        }

        private fun build4x1(
            context: Context,
            appWidgetId: Int,
            data: WeatherData,
            palette: WidgetThemePalette,
        ): RemoteViews {
            return RemoteViews(context.packageName, R.layout.weather_widget_4_1).apply {
                applyRootTheme(this, palette)
                setTextViewText(R.id.weather_temp, formatTemp(data.currentTemp, data.useFahrenheit))
                setTextColor(R.id.weather_temp, palette.onSurface)
                applyCityRow(this, data.city, palette)
                setTextViewText(R.id.weather_condition, conditionLabel(context, data.currentCode))
                setTextColor(R.id.weather_condition, palette.primary)
                applyBgTint(this, R.id.weather_footer, palette.surfaceContainer)
                setTextViewText(
                    R.id.weather_hilo,
                    "H:${formatTemp(data.todayHigh, data.useFahrenheit)}  L:${formatTemp(data.todayLow, data.useFahrenheit)}",
                )
                setTextColor(R.id.weather_hilo, palette.onSurface)
                setTextViewText(
                    R.id.weather_feels_short,
                    context.getString(
                        R.string.weather_feels_short,
                        formatTemp(data.apparentTemp, data.useFahrenheit),
                    ),
                )
                setTextColor(R.id.weather_feels_short, palette.onSurfaceVariant)
                applyCircleBadge(this, data.currentCode, palette)
                setOnClickPendingIntent(R.id.weather_root, openAppIntent(context, appWidgetId))
            }
        }

        private fun build2x2(
            context: Context,
            appWidgetId: Int,
            data: WeatherData,
            palette: WidgetThemePalette,
        ): RemoteViews {
            return RemoteViews(context.packageName, R.layout.weather_widget_2_2).apply {
                applyRootTheme(this, palette)
                applyCityRow(this, data.city, palette)
                applyCircleBadge(this, data.currentCode, palette)
                setTextViewText(R.id.weather_temp, formatTemp(data.currentTemp, data.useFahrenheit))
                setTextColor(R.id.weather_temp, palette.onSurface)
                setTextViewText(R.id.weather_condition, conditionLabel(context, data.currentCode))
                setTextColor(R.id.weather_condition, palette.primary)
                setTextViewText(
                    R.id.weather_hilo,
                    "H:${formatTemp(data.todayHigh, data.useFahrenheit)}  L:${formatTemp(data.todayLow, data.useFahrenheit)}",
                )
                setTextColor(R.id.weather_hilo, palette.onSurfaceVariant)
                bindHourlyPills(context, this, data, palette, maxCount = 3)
                setOnClickPendingIntent(R.id.weather_root, openAppIntent(context, appWidgetId))
            }
        }

        private fun build3x2(
            context: Context,
            appWidgetId: Int,
            data: WeatherData,
            palette: WidgetThemePalette,
        ): RemoteViews {
            return RemoteViews(context.packageName, R.layout.weather_widget_3_2).apply {
                applyRootTheme(this, palette)
                setTextViewText(R.id.weather_temp, formatTemp(data.currentTemp, data.useFahrenheit))
                setTextColor(R.id.weather_temp, palette.onSurface)
                applyCityRow(this, data.city, palette)
                setTextViewText(R.id.weather_condition, conditionLabel(context, data.currentCode))
                setTextColor(R.id.weather_condition, palette.primary)
                setTextViewText(
                    R.id.weather_hilo,
                    "H:${formatTemp(data.todayHigh, data.useFahrenheit)}  L:${formatTemp(data.todayLow, data.useFahrenheit)}",
                )
                setTextColor(R.id.weather_hilo, palette.onSurfaceVariant)
                applyCircleBadge(this, data.currentCode, palette)
                bindHourlyPills(context, this, data, palette, maxCount = 4)
                setOnClickPendingIntent(R.id.weather_root, openAppIntent(context, appWidgetId))
            }
        }

        private fun build4x2(
            context: Context,
            appWidgetId: Int,
            data: WeatherData,
            palette: WidgetThemePalette,
        ): RemoteViews {
            return RemoteViews(context.packageName, R.layout.weather_widget_4_2).apply {
                applyRootTheme(this, palette)
                setTextViewText(R.id.weather_temp, formatTemp(data.currentTemp, data.useFahrenheit))
                setTextColor(R.id.weather_temp, palette.onSurface)
                applyCityRow(this, data.city, palette)
                val cond = conditionLabel(context, data.currentCode)
                val feels = context.getString(
                    R.string.weather_feels_short,
                    formatTemp(data.apparentTemp, data.useFahrenheit),
                )
                setTextViewText(R.id.weather_subtitle, "$cond · $feels")
                setTextColor(R.id.weather_subtitle, palette.primary)
                setTextViewText(
                    R.id.weather_hilo,
                    "H:${formatTemp(data.todayHigh, data.useFahrenheit)}  L:${formatTemp(data.todayLow, data.useFahrenheit)}",
                )
                setTextColor(R.id.weather_hilo, palette.onSurfaceVariant)
                applyCircleBadge(this, data.currentCode, palette)
                bindHourlyPills(context, this, data, palette, maxCount = 5)
                setOnClickPendingIntent(R.id.weather_root, openAppIntent(context, appWidgetId))
            }
        }

        private fun build4x3(
            context: Context,
            appWidgetId: Int,
            data: WeatherData,
            palette: WidgetThemePalette,
        ): RemoteViews {
            return RemoteViews(context.packageName, R.layout.weather_widget_4_3).apply {
                applyRootTheme(this, palette)
                setTextViewText(R.id.weather_temp, formatTemp(data.currentTemp, data.useFahrenheit))
                setTextColor(R.id.weather_temp, palette.onSurface)
                applyCityRow(this, data.city, palette)
                setTextViewText(R.id.weather_condition, conditionLabel(context, data.currentCode))
                setTextColor(R.id.weather_condition, palette.primary)
                val feels = context.getString(
                    R.string.weather_feels_short,
                    formatTemp(data.apparentTemp, data.useFahrenheit),
                )
                setTextViewText(
                    R.id.weather_subtitle,
                    "$feels · H:${formatTemp(data.todayHigh, data.useFahrenheit)} L:${formatTemp(data.todayLow, data.useFahrenheit)}",
                )
                setTextColor(R.id.weather_subtitle, palette.onSurfaceVariant)
                applyCircleBadge(this, data.currentCode, palette)
                bindHourlyPills(context, this, data, palette, maxCount = 5)

                applyBgTint(this, R.id.weather_footer, palette.surfaceContainer)
                WidgetThemeHelper.applyImageTint(this, R.id.weather_humidity_icon, palette.primary)
                setTextViewText(R.id.weather_humidity, "${data.humidity}%")
                setTextColor(R.id.weather_humidity, palette.onSurfaceVariant)
                WidgetThemeHelper.applyImageTint(this, R.id.weather_wind_icon, palette.primary)
                val windUnit = if (data.useFahrenheit) "mph" else "km/h"
                val windValue = if (data.useFahrenheit) {
                    (data.windSpeed * 0.621371).roundToInt()
                } else {
                    data.windSpeed.roundToInt()
                }
                setTextViewText(R.id.weather_wind, "$windValue $windUnit")
                setTextColor(R.id.weather_wind, palette.onSurfaceVariant)
                setTextViewText(R.id.weather_range_low, formatTemp(data.todayLow, data.useFahrenheit))
                setTextColor(R.id.weather_range_low, palette.onSurfaceVariant)
                setTextViewText(R.id.weather_range_high, formatTemp(data.todayHigh, data.useFahrenheit))
                setTextColor(R.id.weather_range_high, palette.onSurface)

                val trackColor = trackBackgroundColor(palette)
                val span = (data.todayHigh - data.todayLow).coerceAtLeast(1.0)
                val currentFrac = ((data.currentTemp - data.todayLow) / span).toFloat().coerceIn(0f, 1f)
                setImageViewBitmap(
                    R.id.weather_range_bar,
                    createRangeBarWithDotBitmap(
                        widthPx = 200,
                        heightPx = 20,
                        currentFraction = currentFrac,
                        trackColor = trackColor,
                        fillColor = palette.primary,
                        dotColor = palette.onSurface,
                        dotRingColor = palette.surfaceContainer,
                    ),
                )
                setOnClickPendingIntent(R.id.weather_root, openAppIntent(context, appWidgetId))
            }
        }

        private fun build4x4(
            context: Context,
            appWidgetId: Int,
            data: WeatherData,
            palette: WidgetThemePalette,
        ): RemoteViews {
            return RemoteViews(context.packageName, R.layout.weather_widget_4_4).apply {
                applyRootTheme(this, palette)
                applyCityRow(this, data.city, palette)

                val updatedText = if (data.updatedAtMs > 0L) {
                    val fmt = SimpleDateFormat("HH:mm", Locale.getDefault())
                    context.getString(R.string.weather_updated, fmt.format(data.updatedAtMs))
                } else {
                    ""
                }
                setTextViewText(R.id.weather_updated, updatedText)
                setTextColor(R.id.weather_updated, palette.onSurfaceVariant)

                setTextViewText(R.id.weather_temp, formatTemp(data.currentTemp, data.useFahrenheit))
                setTextColor(R.id.weather_temp, palette.onSurface)
                setTextViewText(R.id.weather_condition, conditionLabel(context, data.currentCode))
                setTextColor(R.id.weather_condition, palette.primary)
                val feelsLike = context.getString(
                    R.string.weather_feels_like,
                    formatTemp(data.apparentTemp, data.useFahrenheit),
                )
                setTextViewText(
                    R.id.weather_subtitle,
                    "$feelsLike · H:${formatTemp(data.todayHigh, data.useFahrenheit)} L:${formatTemp(data.todayLow, data.useFahrenheit)}",
                )
                setTextColor(R.id.weather_subtitle, palette.onSurfaceVariant)
                applyCircleBadge(this, data.currentCode, palette)

                bindHourlyPills(context, this, data, palette, maxCount = 5)
                applyBgTint(this, R.id.weather_daily_card, palette.surfaceContainer)

                val trackColor = trackBackgroundColor(palette)
                val dividerColor = (palette.outline and 0x00FFFFFF) or (0x44 shl 24)
                val daily = data.daily
                val globalMin = daily.minOfOrNull { it.minTemp } ?: data.todayLow
                val globalMax = daily.maxOfOrNull { it.maxTemp } ?: data.todayHigh
                val span = (globalMax - globalMin).coerceAtLeast(1.0)

                for (i in dailyRowIds.indices) {
                    val entry = daily.getOrNull(i)
                    if (entry == null) {
                        setViewVisibility(dailyRowIds[i], View.GONE)
                        if (i > 0 && i - 1 < dailyDividerIds.size) {
                            setViewVisibility(dailyDividerIds[i - 1], View.GONE)
                        }
                        continue
                    }
                    setViewVisibility(dailyRowIds[i], View.VISIBLE)
                    if (i > 0 && i - 1 < dailyDividerIds.size) {
                        setViewVisibility(dailyDividerIds[i - 1], View.VISIBLE)
                        setInt(dailyDividerIds[i - 1], "setBackgroundColor", dividerColor)
                    }

                    setTextViewText(
                        dailyDayIds[i],
                        if (i == 0) context.getString(R.string.weather_today) else entry.dayLabel,
                    )
                    setTextColor(
                        dailyDayIds[i],
                        if (i == 0) palette.onSurface else palette.onSurfaceVariant,
                    )
                    setImageViewResource(dailyIconIds[i], conditionIconRes(entry.weatherCode))
                    val accent = conditionAccentColor(entry.weatherCode, palette)
                    WidgetThemeHelper.applyImageTint(this, dailyIconIds[i], accent)

                    setTextViewText(dailyLowIds[i], formatTemp(entry.minTemp, data.useFahrenheit))
                    setTextColor(dailyLowIds[i], palette.onSurfaceVariant)
                    setTextViewText(dailyHighIds[i], formatTemp(entry.maxTemp, data.useFahrenheit))
                    setTextColor(dailyHighIds[i], palette.onSurface)

                    val startFrac = ((entry.minTemp - globalMin) / span).toFloat().coerceIn(0f, 0.9f)
                    val endFrac = ((entry.maxTemp - globalMin) / span).toFloat()
                        .coerceIn(startFrac + 0.1f, 1f)
                    val barColor = if (i == 0) palette.primary else accent
                    setImageViewBitmap(
                        dailyBarIds[i],
                        createRangeBarBitmap(
                            widthPx = 220,
                            heightPx = 16,
                            startFraction = startFrac,
                            endFraction = endFrac,
                            trackColor = trackColor,
                            fillColor = barColor,
                        ),
                    )
                }

                setOnClickPendingIntent(R.id.weather_root, openAppIntent(context, appWidgetId))
            }
        }

        private fun applyRootTheme(views: RemoteViews, palette: WidgetThemePalette) {
            applyBgTint(views, R.id.weather_root, palette.surface)
        }

        private fun applyCityRow(views: RemoteViews, city: String, palette: WidgetThemePalette) {
            views.setTextViewText(R.id.weather_city, city)
            views.setTextColor(R.id.weather_city, palette.onSurface)
            WidgetThemeHelper.applyImageTint(views, R.id.weather_location_icon, palette.primary)
        }

        private fun applyCircleBadge(views: RemoteViews, code: Int, palette: WidgetThemePalette) {
            applyBgTint(views, R.id.weather_icon_badge, palette.primaryContainer)
            views.setImageViewResource(R.id.weather_condition_icon, conditionIconRes(code))
            WidgetThemeHelper.applyImageTint(
                views,
                R.id.weather_condition_icon,
                palette.onPrimaryContainer,
            )
        }

        private fun bindHourlyPills(
            context: Context,
            views: RemoteViews,
            data: WeatherData,
            palette: WidgetThemePalette,
            maxCount: Int,
        ) {
            val activeBg = activePillBg(palette)
            val inactiveBg = palette.surfaceContainer
            for (i in 0 until maxCount) {
                val entry = data.hourly.getOrNull(i)
                val isFirst = i == 0
                applyBgTint(views, hourlyPillIds[i], if (isFirst) activeBg else inactiveBg)

                val timeLabel = when {
                    isFirst -> context.getString(R.string.weather_now)
                    entry != null -> entry.timeLabel
                    else -> "--"
                }
                val code = entry?.weatherCode ?: data.currentCode
                val temp = entry?.temperature ?: data.currentTemp

                views.setTextViewText(hourlyTimeIds[i], timeLabel)
                views.setTextColor(
                    hourlyTimeIds[i],
                    if (isFirst) palette.primary else palette.onSurfaceVariant,
                )
                views.setImageViewResource(hourlyIconIds[i], conditionIconRes(code))
                WidgetThemeHelper.applyImageTint(
                    views,
                    hourlyIconIds[i],
                    if (isFirst) palette.onSurface else conditionAccentColor(code, palette),
                )
                views.setTextViewText(hourlyTempIds[i], formatTemp(temp, data.useFahrenheit))
                views.setTextColor(hourlyTempIds[i], palette.onSurface)
            }
        }

        private fun applyBgTint(views: RemoteViews, viewId: Int, color: Int) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
                views.setColorStateList(
                    viewId,
                    "setBackgroundTintList",
                    ColorStateList.valueOf(color),
                )
            } else {
                views.setInt(viewId, "setBackgroundColor", color)
            }
        }

        private fun activePillBg(palette: WidgetThemePalette): Int {
            return if (palette.isDark) {
                blendColors(palette.surfaceContainer, palette.primary, 0.20f)
            } else {
                blendColors(palette.surfaceContainer, palette.primary, 0.16f)
            }
        }

        private fun trackBackgroundColor(palette: WidgetThemePalette): Int {
            return blendColors(palette.surfaceContainer, palette.onSurface, 0.14f)
        }

        private fun blendColors(base: Int, overlay: Int, amount: Float): Int {
            val inv = 1f - amount
            val r = (android.graphics.Color.red(base) * inv + android.graphics.Color.red(overlay) * amount).roundToInt()
            val g = (android.graphics.Color.green(base) * inv + android.graphics.Color.green(overlay) * amount).roundToInt()
            val b = (android.graphics.Color.blue(base) * inv + android.graphics.Color.blue(overlay) * amount).roundToInt()
            return android.graphics.Color.rgb(r, g, b)
        }

        private fun rainAccentColor(isDark: Boolean): Int =
            if (isDark) 0xFF7EB5FF.toInt() else 0xFF1E67B3.toInt()

        private fun sunAccentColor(isDark: Boolean): Int =
            if (isDark) 0xFFFFDEB4.toInt() else 0xFF9A6700.toInt()

        private fun conditionAccentColor(code: Int, palette: WidgetThemePalette): Int {
            return when {
                code == 0 || code == 1 || code == 2 -> sunAccentColor(palette.isDark)
                code in 51..67 || code in 71..86 -> rainAccentColor(palette.isDark)
                else -> palette.primary
            }
        }

        private fun conditionIconRes(code: Int): Int {
            return when {
                code == 0 -> R.drawable.ic_weather_sunny
                code == 1 || code == 2 -> R.drawable.ic_weather_partly_cloudy
                code == 3 -> R.drawable.ic_weather_cloud
                code in 45..48 -> R.drawable.ic_weather_fog
                code in 51..67 -> R.drawable.ic_weather_rain
                code in 71..77 -> R.drawable.ic_weather_snow
                code in 80..82 -> R.drawable.ic_weather_rain
                code in 85..86 -> R.drawable.ic_weather_snow
                code in 95..99 -> R.drawable.ic_weather_thunder
                else -> R.drawable.ic_weather_partly_cloudy
            }
        }

        private fun conditionLabel(context: Context, code: Int): String {
            val resId = when {
                code == 0 -> R.string.weather_cond_clear
                code == 1 || code == 2 -> R.string.weather_cond_partly_cloudy
                code == 3 -> R.string.weather_cond_overcast
                code in 45..48 -> R.string.weather_cond_fog
                code in 51..57 -> R.string.weather_cond_drizzle
                code in 61..67 -> R.string.weather_cond_rain
                code in 71..77 -> R.string.weather_cond_snow
                code in 80..82 -> R.string.weather_cond_rain_showers
                code in 85..86 -> R.string.weather_cond_snow_showers
                code in 95..99 -> R.string.weather_cond_thunder
                else -> R.string.weather_cond_unknown
            }
            return context.getString(resId)
        }

        private fun formatTemp(celsius: Double, useFahrenheit: Boolean): String {
            val value = if (useFahrenheit) (celsius * 9.0 / 5.0) + 32.0 else celsius
            return "${value.roundToInt()}°"
        }

        private fun createRangeBarBitmap(
            widthPx: Int,
            heightPx: Int,
            startFraction: Float,
            endFraction: Float,
            trackColor: Int,
            fillColor: Int,
        ): Bitmap {
            val bitmap = Bitmap.createBitmap(widthPx, heightPx, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG)
            val radius = heightPx / 2f

            paint.color = trackColor
            canvas.drawRoundRect(
                RectF(0f, 0f, widthPx.toFloat(), heightPx.toFloat()),
                radius,
                radius,
                paint,
            )

            paint.color = fillColor
            val left = (widthPx * startFraction).coerceIn(0f, widthPx - heightPx.toFloat())
            val right = (widthPx * endFraction).coerceIn(left + heightPx.toFloat(), widthPx.toFloat())
            canvas.drawRoundRect(
                RectF(left, 0f, right, heightPx.toFloat()),
                radius,
                radius,
                paint,
            )
            return bitmap
        }

        private fun createRangeBarWithDotBitmap(
            widthPx: Int,
            heightPx: Int,
            currentFraction: Float,
            trackColor: Int,
            fillColor: Int,
            dotColor: Int,
            dotRingColor: Int,
        ): Bitmap {
            val bitmap = Bitmap.createBitmap(widthPx, heightPx, Bitmap.Config.ARGB_8888)
            val canvas = Canvas(bitmap)
            val paint = Paint(Paint.ANTI_ALIAS_FLAG)
            val barHeight = heightPx * 0.55f
            val top = (heightPx - barHeight) / 2f
            val bottom = top + barHeight
            val radius = barHeight / 2f

            paint.color = trackColor
            canvas.drawRoundRect(
                RectF(0f, top, widthPx.toFloat(), bottom),
                radius,
                radius,
                paint,
            )

            val dotOuterRadius = heightPx / 2f
            val dotX = (dotOuterRadius + currentFraction * (widthPx - 2f * dotOuterRadius))
                .coerceIn(dotOuterRadius, widthPx - dotOuterRadius)

            paint.color = fillColor
            canvas.drawRoundRect(
                RectF(0f, top, dotX.coerceAtLeast(barHeight), bottom),
                radius,
                radius,
                paint,
            )

            val cy = heightPx / 2f
            paint.color = dotRingColor
            canvas.drawCircle(dotX, cy, dotOuterRadius, paint)
            paint.color = dotColor
            canvas.drawCircle(dotX, cy, dotOuterRadius * 0.65f, paint)
            return bitmap
        }

        private fun loadWeatherData(context: Context): WeatherData {
            val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val rawLocation = prefs.getString(LOCATION_KEY, null)
            val rawData = prefs.getString(DATA_KEY, null)

            var city = DEFAULT_CITY
            var lat = DEFAULT_LAT
            var lon = DEFAULT_LON

            if (!rawLocation.isNullOrBlank()) {
                try {
                    val locObj = JSONObject(rawLocation)
                    city = locObj.optString("name", city).ifBlank { city }
                    lat = locObj.optDouble("latitude", lat)
                    lon = locObj.optDouble("longitude", lon)
                } catch (_: Exception) {
                }
            }

            if (!rawData.isNullOrBlank()) {
                try {
                    val obj = JSONObject(rawData)
                    val locObj = obj.optJSONObject("location")
                    if (locObj != null) {
                        city = locObj.optString("name", city).ifBlank { city }
                        lat = locObj.optDouble("latitude", lat)
                        lon = locObj.optDouble("longitude", lon)
                    }
                    val currentTemp = obj.optDouble("currentTemperature", 18.0)
                    val currentCode = obj.optInt("currentWeatherCode", 2)
                    val apparentTemp = obj.optDouble("apparentTemperature", currentTemp)
                    val humidity = obj.optInt("relativeHumidity", 64)
                    val windSpeed = obj.optDouble("windSpeed", 14.0)
                    val useFahrenheit = obj.optBoolean("useFahrenheit", false)
                    val updatedAtMs = obj.optLong("updatedAtMs", 0L)

                    val hourly = parseHourly(obj.optJSONArray("hourly"))
                    val daily = parseDaily(obj.optJSONArray("daily"))
                    val todayHigh = daily.firstOrNull()?.maxTemp ?: (currentTemp + 3.0)
                    val todayLow = daily.firstOrNull()?.minTemp ?: (currentTemp - 5.0)

                    return WeatherData(
                        city = city,
                        latitude = lat,
                        longitude = lon,
                        currentTemp = currentTemp,
                        currentCode = currentCode,
                        apparentTemp = apparentTemp,
                        humidity = humidity,
                        windSpeed = windSpeed,
                        todayHigh = todayHigh,
                        todayLow = todayLow,
                        hourly = hourly,
                        daily = daily,
                        useFahrenheit = useFahrenheit,
                        updatedAtMs = updatedAtMs,
                    )
                } catch (_: Exception) {
                }
            }

            return defaultData(city, lat, lon)
        }

        private fun parseHourly(array: JSONArray?): List<HourlyEntry> {
            if (array == null) return emptyList()
            val result = ArrayList<HourlyEntry>(array.length())
            val timeFmt = SimpleDateFormat("HH:mm", Locale.getDefault())
            for (i in 0 until array.length()) {
                val item = array.optJSONObject(i) ?: continue
                val timeStr = item.optString("time", "")
                val label = formatHourLabel(timeStr, timeFmt)
                result.add(
                    HourlyEntry(
                        timeLabel = label,
                        temperature = item.optDouble("temperature", 18.0),
                        weatherCode = item.optInt("weatherCode", 2),
                    ),
                )
            }
            return result
        }

        private fun parseDaily(array: JSONArray?): List<DailyEntry> {
            if (array == null) return emptyList()
            val result = ArrayList<DailyEntry>(array.length())
            val dayFmt = SimpleDateFormat("EEE", Locale.getDefault())
            for (i in 0 until array.length()) {
                val item = array.optJSONObject(i) ?: continue
                val dateStr = item.optString("date", "")
                val dayLabel = formatDayLabel(dateStr, dayFmt)
                result.add(
                    DailyEntry(
                        dayLabel = dayLabel,
                        minTemp = item.optDouble("minTemperature", 13.0),
                        maxTemp = item.optDouble("maxTemperature", 21.0),
                        weatherCode = item.optInt("weatherCode", 2),
                    ),
                )
            }
            return result
        }

        private fun formatHourLabel(iso: String, fmt: SimpleDateFormat): String {
            return try {
                val tIndex = iso.indexOf('T')
                if (tIndex >= 0 && iso.length >= tIndex + 6) {
                    iso.substring(tIndex + 1, tIndex + 6)
                } else {
                    fmt.format(System.currentTimeMillis())
                }
            } catch (_: Exception) {
                "--"
            }
        }

        private fun formatDayLabel(iso: String, fmt: SimpleDateFormat): String {
            return try {
                val datePart = if (iso.length >= 10) iso.substring(0, 10) else iso
                val parsed = SimpleDateFormat("yyyy-MM-dd", Locale.US).parse(datePart)
                if (parsed != null) fmt.format(parsed) else "--"
            } catch (_: Exception) {
                "--"
            }
        }

        private fun defaultData(city: String, lat: Double, lon: Double): WeatherData {
            val cal = Calendar.getInstance()
            val hourFmt = SimpleDateFormat("HH:00", Locale.getDefault())
            val dayFmt = SimpleDateFormat("EEE", Locale.getDefault())
            val hourly = (0 until 5).map { offset ->
                val c = cal.clone() as Calendar
                c.add(Calendar.HOUR_OF_DAY, offset)
                HourlyEntry(
                    timeLabel = hourFmt.format(c.time),
                    temperature = 18.0 + if (offset in 1..2) offset else 0,
                    weatherCode = if (offset == 0) 2 else if (offset <= 2) 0 else if (offset == 3) 3 else 61,
                )
            }
            val daily = (0 until 5).map { offset ->
                val c = cal.clone() as Calendar
                c.add(Calendar.DAY_OF_YEAR, offset)
                DailyEntry(
                    dayLabel = dayFmt.format(c.time),
                    minTemp = 12.0 + (offset % 3),
                    maxTemp = 19.0 + ((offset + 1) % 4),
                    weatherCode = when (offset) {
                        0 -> 2
                        1 -> 0
                        2 -> 61
                        3 -> 3
                        else -> 0
                    },
                )
            }
            return WeatherData(
                city = city,
                latitude = lat,
                longitude = lon,
                currentTemp = 18.0,
                currentCode = 2,
                apparentTemp = 17.0,
                humidity = 64,
                windSpeed = 14.0,
                todayHigh = 21.0,
                todayLow = 13.0,
                hourly = hourly,
                daily = daily,
                useFahrenheit = false,
                updatedAtMs = 0L,
            )
        }

        private fun maybeFetchInBackground(context: Context, updatedAtMs: Long) {
            val now = System.currentTimeMillis()
            if (updatedAtMs > 0L && now - updatedAtMs < STALE_MS) return
            if (!fetchInFlight.compareAndSet(false, true)) return

            val appContext = context.applicationContext
            executor.execute {
                try {
                    fetchAndPersist(appContext)
                } finally {
                    fetchInFlight.set(false)
                }
            }
        }

        private fun fetchAndPersist(context: Context) {
            val current = loadWeatherData(context)
            val urlString =
                "https://api.open-meteo.com/v1/forecast" +
                    "?latitude=${current.latitude}" +
                    "&longitude=${current.longitude}" +
                    "&current=temperature_2m,apparent_temperature,relative_humidity_2m,wind_speed_10m,weather_code" +
                    "&hourly=temperature_2m,weather_code" +
                    "&daily=temperature_2m_max,temperature_2m_min,weather_code" +
                    "&forecast_days=5" +
                    "&timezone=auto"
            var connection: HttpURLConnection? = null
            try {
                connection = (URL(urlString).openConnection() as HttpURLConnection).apply {
                    connectTimeout = 8000
                    readTimeout = 8000
                    requestMethod = "GET"
                }
                if (connection.responseCode !in 200..299) return
                val body = connection.inputStream.bufferedReader().use { it.readText() }
                val json = JSONObject(body)
                val curr = json.getJSONObject("current")
                val hourlyJson = json.getJSONObject("hourly")
                val times = hourlyJson.getJSONArray("time")
                val temps = hourlyJson.getJSONArray("temperature_2m")
                val codes = hourlyJson.getJSONArray("weather_code")

                val nowHourPrefix = SimpleDateFormat("yyyy-MM-dd'T'HH", Locale.US)
                    .format(System.currentTimeMillis())
                val hourlyArray = JSONArray()
                var started = false
                for (i in 0 until times.length()) {
                    val t = times.getString(i)
                    if (!started && t >= nowHourPrefix) {
                        started = true
                    }
                    if (started && hourlyArray.length() < 5) {
                        hourlyArray.put(
                            JSONObject().apply {
                                put("time", t)
                                put("temperature", temps.getDouble(i))
                                put("weatherCode", codes.getInt(i))
                            },
                        )
                    }
                }

                val dailyArray = JSONArray()
                val dailyJson = json.optJSONObject("daily")
                if (dailyJson != null) {
                    val dTimes = dailyJson.optJSONArray("time") ?: JSONArray()
                    val dMax = dailyJson.optJSONArray("temperature_2m_max") ?: JSONArray()
                    val dMin = dailyJson.optJSONArray("temperature_2m_min") ?: JSONArray()
                    val dCodes = dailyJson.optJSONArray("weather_code") ?: JSONArray()
                    val count = minOf(5, dTimes.length(), dMax.length(), dMin.length(), dCodes.length())
                    for (i in 0 until count) {
                        dailyArray.put(
                            JSONObject().apply {
                                put("date", dTimes.getString(i))
                                put("minTemperature", dMin.getDouble(i))
                                put("maxTemperature", dMax.getDouble(i))
                                put("weatherCode", dCodes.getInt(i))
                            },
                        )
                    }
                }

                val payload = JSONObject().apply {
                    put(
                        "location",
                        JSONObject().apply {
                            put("name", current.city)
                            put("latitude", current.latitude)
                            put("longitude", current.longitude)
                        },
                    )
                    put("currentTemperature", curr.getDouble("temperature_2m"))
                    put("currentWeatherCode", curr.getInt("weather_code"))
                    put("apparentTemperature", curr.optDouble("apparent_temperature", curr.getDouble("temperature_2m")))
                    put("relativeHumidity", curr.optInt("relative_humidity_2m", current.humidity))
                    put("windSpeed", curr.optDouble("wind_speed_10m", current.windSpeed))
                    put("hourly", hourlyArray)
                    put("daily", dailyArray)
                    put("useFahrenheit", current.useFahrenheit)
                    put("updatedAtMs", System.currentTimeMillis())
                }

                context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                    .edit()
                    .putString(DATA_KEY, payload.toString())
                    .apply()

                val manager = AppWidgetManager.getInstance(context)
                val component = ComponentName(context, WeatherWidget::class.java)
                val ids = manager.getAppWidgetIds(component)
                ids.forEach { updateAppWidget(context, manager, it) }
            } catch (_: Exception) {
                // Keep showing cached data on failure.
            } finally {
                connection?.disconnect()
            }
        }
    }

    override fun onUpdate(
        context: Context,
        appWidgetManager: AppWidgetManager,
        appWidgetIds: IntArray,
    ) {
        appWidgetIds.forEach { updateAppWidget(context, appWidgetManager, it) }
        WidgetPreviewHelper.updateWeatherPreview(context)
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
            maybeFetchInBackground(context, updatedAtMs = 0L)
        }
    }
}

private data class HourlyEntry(
    val timeLabel: String,
    val temperature: Double,
    val weatherCode: Int,
)

private data class DailyEntry(
    val dayLabel: String,
    val minTemp: Double,
    val maxTemp: Double,
    val weatherCode: Int,
)

private data class WeatherData(
    val city: String,
    val latitude: Double,
    val longitude: Double,
    val currentTemp: Double,
    val currentCode: Int,
    val apparentTemp: Double,
    val humidity: Int,
    val windSpeed: Double,
    val todayHigh: Double,
    val todayLow: Double,
    val hourly: List<HourlyEntry>,
    val daily: List<DailyEntry>,
    val useFahrenheit: Boolean,
    val updatedAtMs: Long,
)
