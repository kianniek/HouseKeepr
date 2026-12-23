package com.kianhamidi.housekeepr

import android.content.Context
import android.content.res.ColorStateList
import android.content.res.Configuration
import android.os.Build
import android.widget.RemoteViews
import org.json.JSONObject

data class WidgetThemePalette(
    val isDark: Boolean,
    val surface: Int,
    val surfaceContainer: Int,
    val onSurface: Int,
    val onSurfaceVariant: Int,
    val primary: Int,
    val onPrimary: Int,
    val primaryContainer: Int,
    val onPrimaryContainer: Int,
    val outline: Int,
    val surfaceRes: Int = 0,
    val onSurfaceRes: Int = 0,
    val onSurfaceVariantRes: Int = 0,
    val primaryRes: Int = 0,
    val onPrimaryRes: Int = 0,
    val primaryContainerRes: Int = 0,
    val onPrimaryContainerRes: Int = 0,
    val switchThumbRes: Int = 0,
    val switchTrackRes: Int = 0,
)

object WidgetThemeHelper {
    private const val PREFS = "HomeWidgetPreferences"
    private const val THEME_TYPE_KEY = "widget_theme_type"
    private const val MODE_KEY = "widget_theme_mode"
    private const val LIGHT_COLORS_KEY = "widget_theme_colors_light"
    private const val DARK_COLORS_KEY = "widget_theme_colors_dark"

    fun resolve(context: Context): WidgetThemePalette {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val themeType = prefs.getString(THEME_TYPE_KEY, null)
        val mode = prefs.getString(MODE_KEY, "system") ?: "system"
        val isDark = when (mode) {
            "dark" -> true
            "light" -> false
            else -> {
                val nightFlags = context.resources.configuration.uiMode and
                    Configuration.UI_MODE_NIGHT_MASK
                nightFlags == Configuration.UI_MODE_NIGHT_YES
            }
        }

        if (themeType == "dynamic" && Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            resolveSystemDynamic(context, mode, isDark)?.let { return it }
        }

        val jsonStr = prefs.getString(if (isDark) DARK_COLORS_KEY else LIGHT_COLORS_KEY, null)
        if (!jsonStr.isNullOrBlank()) {
            try {
                val obj = JSONObject(jsonStr)
                return WidgetThemePalette(
                    isDark = isDark,
                    surface = obj.colorInt("surface", defaultSurface(isDark)),
                    surfaceContainer = obj.colorInt("surfaceContainer", defaultSurfaceContainer(isDark)),
                    onSurface = obj.colorInt("onSurface", defaultOnSurface(isDark)),
                    onSurfaceVariant = obj.colorInt("onSurfaceVariant", defaultOnSurfaceVariant(isDark)),
                    primary = obj.colorInt("primary", defaultPrimary(isDark)),
                    onPrimary = obj.colorInt("onPrimary", defaultOnPrimary(isDark)),
                    primaryContainer = obj.colorInt("primaryContainer", defaultPrimaryContainer(isDark)),
                    onPrimaryContainer = obj.colorInt("onPrimaryContainer", defaultOnPrimaryContainer(isDark)),
                    outline = obj.colorInt("outline", defaultOutline(isDark)),
                )
            } catch (_: Exception) {
                // Fall back to defaults
            }
        }

        return WidgetThemePalette(
            isDark = isDark,
            surface = defaultSurface(isDark),
            surfaceContainer = defaultSurfaceContainer(isDark),
            onSurface = defaultOnSurface(isDark),
            onSurfaceVariant = defaultOnSurfaceVariant(isDark),
            primary = defaultPrimary(isDark),
            onPrimary = defaultOnPrimary(isDark),
            primaryContainer = defaultPrimaryContainer(isDark),
            onPrimaryContainer = defaultOnPrimaryContainer(isDark),
            outline = defaultOutline(isDark),
        )
    }

    fun applyRoundedBackground(
        views: RemoteViews,
        viewId: Int,
        color: Int,
        colorRes: Int = 0,
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            when {
                colorRes == R.color.widget_dynamic_surface -> {
                    // Let the XML @drawable/app_widget_background (@color/widget_dynamic_surface)
                    // drive the root surface so Wallpaper & Style previews re-theme it live.
                    views.setColorStateList(viewId, "setBackgroundTintList", null)
                }
                colorRes != 0 -> {
                    views.setColorStateList(viewId, "setBackgroundTintList", colorRes)
                }
                else -> {
                    views.setColorStateList(
                        viewId,
                        "setBackgroundTintList",
                        ColorStateList.valueOf(color),
                    )
                }
            }
        }
        // Pre-API 31: RemoteViews lacks setBackgroundTintList, and setBackgroundColor
        // replaces rounded XML shape drawables with a flat rectangle. Leaving the
        // XML drawable untouched preserves rounded corners and pill shapes.
    }

    fun applyTextColor(
        views: RemoteViews,
        viewId: Int,
        color: Int,
        colorRes: Int = 0,
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S && colorRes != 0) {
            views.setColor(viewId, "setTextColor", colorRes)
        } else {
            views.setTextColor(viewId, color)
        }
    }

    fun applyImageTint(
        views: RemoteViews,
        viewId: Int,
        color: Int,
        colorRes: Int = 0,
    ) {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (colorRes != 0) {
                views.setColorStateList(viewId, "setImageTintList", colorRes)
            } else {
                views.setColorStateList(
                    viewId,
                    "setImageTintList",
                    ColorStateList.valueOf(color),
                )
            }
        } else {
            views.setInt(viewId, "setColorFilter", color)
        }
    }

    fun applySwitchTint(views: RemoteViews, viewId: Int, palette: WidgetThemePalette) {
        applyTextColor(views, viewId, palette.onSurfaceVariant, palette.onSurfaceVariantRes)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            if (palette.switchThumbRes != 0) {
                views.setColorStateList(viewId, "setThumbTintList", palette.switchThumbRes)
            } else {
                val states = arrayOf(
                    intArrayOf(android.R.attr.state_checked),
                    intArrayOf(),
                )
                views.setColorStateList(
                    viewId,
                    "setThumbTintList",
                    ColorStateList(states, intArrayOf(palette.primary, palette.outline)),
                )
            }
            if (palette.switchTrackRes != 0) {
                views.setColorStateList(viewId, "setTrackTintList", palette.switchTrackRes)
            } else {
                val states = arrayOf(
                    intArrayOf(android.R.attr.state_checked),
                    intArrayOf(),
                )
                views.setColorStateList(
                    viewId,
                    "setTrackTintList",
                    ColorStateList(states, intArrayOf(palette.primaryContainer, palette.surfaceContainer)),
                )
            }
        }
    }

    private fun resolveSystemDynamic(
        context: Context,
        mode: String,
        isDark: Boolean,
    ): WidgetThemePalette? {
        if (Build.VERSION.SDK_INT < Build.VERSION_CODES.S) return null
        return try {
            val useDayNightResources = mode == "system"
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                val surfaceId = if (useDayNightResources) R.color.widget_dynamic_surface
                    else if (isDark) android.R.color.system_accent2_800
                    else android.R.color.system_accent2_100
                val onSurfaceId = if (useDayNightResources) R.color.widget_dynamic_on_surface
                    else if (isDark) android.R.color.system_on_surface_dark
                    else android.R.color.system_on_surface_light
                val onSurfaceVariantId = if (useDayNightResources) R.color.widget_dynamic_on_surface_variant
                    else if (isDark) android.R.color.system_on_surface_variant_dark
                    else android.R.color.system_on_surface_variant_light
                val primaryId = if (useDayNightResources) R.color.widget_dynamic_primary
                    else if (isDark) android.R.color.system_primary_dark
                    else android.R.color.system_primary_light
                val onPrimaryId = if (useDayNightResources) R.color.widget_dynamic_on_primary
                    else if (isDark) android.R.color.system_on_primary_dark
                    else android.R.color.system_on_primary_light
                val primaryContainerId = if (useDayNightResources) R.color.widget_dynamic_primary_container
                    else if (isDark) android.R.color.system_primary_container_dark
                    else android.R.color.system_primary_container_light
                val onPrimaryContainerId = if (useDayNightResources) R.color.widget_dynamic_on_primary_container
                    else if (isDark) android.R.color.system_on_primary_container_dark
                    else android.R.color.system_on_primary_container_light

                WidgetThemePalette(
                    isDark = isDark,
                    surface = context.getColor(surfaceId),
                    surfaceContainer = context.getColor(
                        if (isDark) android.R.color.system_surface_container_high_dark
                        else android.R.color.system_surface_container_high_light,
                    ),
                    onSurface = context.getColor(onSurfaceId),
                    onSurfaceVariant = context.getColor(onSurfaceVariantId),
                    primary = context.getColor(primaryId),
                    onPrimary = context.getColor(onPrimaryId),
                    primaryContainer = context.getColor(primaryContainerId),
                    onPrimaryContainer = context.getColor(onPrimaryContainerId),
                    outline = context.getColor(
                        if (isDark) android.R.color.system_outline_dark
                        else android.R.color.system_outline_light,
                    ),
                    surfaceRes = surfaceId,
                    onSurfaceRes = onSurfaceId,
                    onSurfaceVariantRes = onSurfaceVariantId,
                    primaryRes = primaryId,
                    onPrimaryRes = onPrimaryId,
                    primaryContainerRes = primaryContainerId,
                    onPrimaryContainerRes = onPrimaryContainerId,
                    switchThumbRes = if (useDayNightResources) R.color.widget_dynamic_switch_thumb else 0,
                    switchTrackRes = if (useDayNightResources) R.color.widget_dynamic_switch_track else 0,
                )
            } else {
                val surfaceId = if (useDayNightResources) R.color.widget_dynamic_surface
                    else if (isDark) android.R.color.system_accent2_800
                    else android.R.color.system_accent2_100
                val onSurfaceId = if (useDayNightResources) R.color.widget_dynamic_on_surface
                    else if (isDark) android.R.color.system_neutral1_50
                    else android.R.color.system_neutral1_900
                val onSurfaceVariantId = if (useDayNightResources) R.color.widget_dynamic_on_surface_variant
                    else if (isDark) android.R.color.system_neutral2_200
                    else android.R.color.system_neutral2_700
                val primaryId = if (useDayNightResources) R.color.widget_dynamic_primary
                    else if (isDark) android.R.color.system_accent1_200
                    else android.R.color.system_accent1_600
                val onPrimaryId = if (useDayNightResources) R.color.widget_dynamic_on_primary
                    else if (isDark) android.R.color.system_accent1_900
                    else android.R.color.system_accent1_0
                val primaryContainerId = if (useDayNightResources) R.color.widget_dynamic_primary_container
                    else if (isDark) android.R.color.system_accent1_700
                    else android.R.color.system_accent1_100
                val onPrimaryContainerId = if (useDayNightResources) R.color.widget_dynamic_on_primary_container
                    else if (isDark) android.R.color.system_accent1_100
                    else android.R.color.system_accent1_900

                WidgetThemePalette(
                    isDark = isDark,
                    surface = context.getColor(surfaceId),
                    surfaceContainer = context.getColor(
                        if (isDark) android.R.color.system_accent2_800
                        else android.R.color.system_accent2_100,
                    ),
                    onSurface = context.getColor(onSurfaceId),
                    onSurfaceVariant = context.getColor(onSurfaceVariantId),
                    primary = context.getColor(primaryId),
                    onPrimary = context.getColor(onPrimaryId),
                    primaryContainer = context.getColor(primaryContainerId),
                    onPrimaryContainer = context.getColor(onPrimaryContainerId),
                    outline = context.getColor(
                        if (isDark) android.R.color.system_neutral2_500
                        else android.R.color.system_neutral2_400,
                    ),
                    surfaceRes = surfaceId,
                    onSurfaceRes = onSurfaceId,
                    onSurfaceVariantRes = onSurfaceVariantId,
                    primaryRes = primaryId,
                    onPrimaryRes = onPrimaryId,
                    primaryContainerRes = primaryContainerId,
                    onPrimaryContainerRes = onPrimaryContainerId,
                    switchThumbRes = if (useDayNightResources) R.color.widget_dynamic_switch_thumb else 0,
                    switchTrackRes = if (useDayNightResources) R.color.widget_dynamic_switch_track else 0,
                )
            }
        } catch (_: Exception) {
            null
        }
    }

    private fun JSONObject.colorInt(key: String, fallback: Int): Int =
        if (has(key) && !isNull(key)) optLong(key, fallback.toLong()).toInt() else fallback

    private fun defaultSurface(isDark: Boolean) =
        if (isDark) 0xFF121212.toInt() else 0xFFFFFFFF.toInt()

    private fun defaultSurfaceContainer(isDark: Boolean) =
        if (isDark) 0xFF1E1E1E.toInt() else 0xFFF5F5F5.toInt()

    private fun defaultOnSurface(isDark: Boolean) =
        if (isDark) 0xFFECECEC.toInt() else 0xFF1F1F1F.toInt()

    private fun defaultOnSurfaceVariant(isDark: Boolean) =
        if (isDark) 0xFFB0B0B0.toInt() else 0xFF616161.toInt()

    private fun defaultPrimary(isDark: Boolean) =
        if (isDark) 0xFFFFAB40.toInt() else 0xFFC65102.toInt()

    private fun defaultOnPrimary(isDark: Boolean) =
        if (isDark) 0xFF000000.toInt() else 0xFFFFFFFF.toInt()

    private fun defaultPrimaryContainer(isDark: Boolean) =
        if (isDark) 0xFF6E3200.toInt() else 0xFFFFE0B2.toInt()

    private fun defaultOnPrimaryContainer(isDark: Boolean) =
        if (isDark) 0xFFFFE0B2.toInt() else 0xFF3E1700.toInt()

    private fun defaultOutline(isDark: Boolean) =
        if (isDark) 0xFF333333.toInt() else 0xFFBDBDBD.toInt()
}
