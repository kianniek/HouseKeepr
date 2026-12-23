package com.kianhamidi.housekeepr

import android.content.Context
import android.content.Intent
import android.os.Build
import android.view.View
import android.widget.RemoteViews
import android.widget.RemoteViewsService

data class DebugColorSwatch(
    val name: String,
    val group: String,
    val colorInt: Int,
    val colorRes: Int = 0,
) {
    val hex: String
        get() = String.format("#%08X", colorInt)
}

class DebugColorRemoteViewsService : RemoteViewsService() {
    override fun onGetViewFactory(intent: Intent): RemoteViewsFactory {
        return DebugColorRemoteViewsFactory(applicationContext)
    }
}

private class DebugColorRemoteViewsFactory(
    private val context: Context,
) : RemoteViewsService.RemoteViewsFactory {

    private var swatches: List<DebugColorSwatch> = emptyList()

    override fun onCreate() {
        loadSwatches()
    }

    override fun onDataSetChanged() {
        loadSwatches()
    }

    override fun onDestroy() {
        swatches = emptyList()
    }

    override fun getCount(): Int = swatches.size

    override fun getViewAt(position: Int): RemoteViews {
        val views = RemoteViews(context.packageName, R.layout.debug_color_item)
        if (position < 0 || position >= swatches.size) return views

        val swatch = swatches[position]
        val palette = WidgetThemeHelper.resolve(context)

        views.setViewVisibility(
            R.id.swatch_divider,
            if (position > 0) View.VISIBLE else View.GONE,
        )
        WidgetThemeHelper.applyRoundedBackground(
            views,
            R.id.swatch_fill,
            swatch.colorInt,
            swatch.colorRes,
        )
        views.setTextViewText(R.id.swatch_name, swatch.name)
        views.setTextViewText(R.id.swatch_meta, "${swatch.hex} · ${swatch.group}")
        WidgetThemeHelper.applyTextColor(views, R.id.swatch_name, palette.onSurface, palette.onSurfaceRes)
        WidgetThemeHelper.applyTextColor(views, R.id.swatch_meta, palette.onSurfaceVariant, palette.onSurfaceVariantRes)

        val fillIn = Intent().apply {
            putExtra(DebugColorWidget.EXTRA_SWATCH_NAME, swatch.name)
            putExtra(DebugColorWidget.EXTRA_SWATCH_HEX, swatch.hex)
        }
        views.setOnClickFillInIntent(R.id.swatch_row, fillIn)
        return views
    }

    override fun getLoadingView(): RemoteViews? = null

    override fun getViewTypeCount(): Int = 1

    override fun getItemId(position: Int): Long = position.toLong()

    override fun hasStableIds(): Boolean = true

    private fun loadSwatches() {
        val list = mutableListOf<DebugColorSwatch>()
        val palette = WidgetThemeHelper.resolve(context)

        // 1) Resolved WidgetThemePalette tokens
        list.add(DebugColorSwatch("palette.surface", "Palette", palette.surface, palette.surfaceRes))
        list.add(DebugColorSwatch("palette.surfaceContainer", "Palette", palette.surfaceContainer))
        list.add(DebugColorSwatch("palette.onSurface", "Palette", palette.onSurface, palette.onSurfaceRes))
        list.add(DebugColorSwatch("palette.onSurfaceVariant", "Palette", palette.onSurfaceVariant, palette.onSurfaceVariantRes))
        list.add(DebugColorSwatch("palette.primary", "Palette", palette.primary, palette.primaryRes))
        list.add(DebugColorSwatch("palette.onPrimary", "Palette", palette.onPrimary, palette.onPrimaryRes))
        list.add(DebugColorSwatch("palette.primaryContainer", "Palette", palette.primaryContainer, palette.primaryContainerRes))
        list.add(DebugColorSwatch("palette.onPrimaryContainer", "Palette", palette.onPrimaryContainer, palette.onPrimaryContainerRes))
        list.add(DebugColorSwatch("palette.outline", "Palette", palette.outline))

        // 2) Live app widget_dynamic_* resources (API 31+)
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.S) {
            fun addRes(label: String, group: String, resId: Int) {
                try {
                    list.add(DebugColorSwatch(label, group, context.getColor(resId), resId))
                } catch (_: Exception) {
                }
            }

            addRes("R.color.widget_dynamic_surface", "Dynamic", R.color.widget_dynamic_surface)
            addRes("R.color.widget_dynamic_on_surface", "Dynamic", R.color.widget_dynamic_on_surface)
            addRes("R.color.widget_dynamic_on_surface_variant", "Dynamic", R.color.widget_dynamic_on_surface_variant)
            addRes("R.color.widget_dynamic_primary", "Dynamic", R.color.widget_dynamic_primary)
            addRes("R.color.widget_dynamic_on_primary", "Dynamic", R.color.widget_dynamic_on_primary)
            addRes("R.color.widget_dynamic_primary_container", "Dynamic", R.color.widget_dynamic_primary_container)
            addRes("R.color.widget_dynamic_on_primary_container", "Dynamic", R.color.widget_dynamic_on_primary_container)

            // 3) API 34+ semantic Material You tokens
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.UPSIDE_DOWN_CAKE) {
                addRes("system_primary_light", "M3 Light", android.R.color.system_primary_light)
                addRes("system_on_primary_light", "M3 Light", android.R.color.system_on_primary_light)
                addRes("system_primary_container_light", "M3 Light", android.R.color.system_primary_container_light)
                addRes("system_on_primary_container_light", "M3 Light", android.R.color.system_on_primary_container_light)
                addRes("system_secondary_container_light", "M3 Light", android.R.color.system_secondary_container_light)
                addRes("system_on_secondary_container_light", "M3 Light", android.R.color.system_on_secondary_container_light)
                addRes("system_tertiary_container_light", "M3 Light", android.R.color.system_tertiary_container_light)
                addRes("system_surface_container_light", "M3 Light", android.R.color.system_surface_container_light)
                addRes("system_surface_container_high_light", "M3 Light", android.R.color.system_surface_container_high_light)
                addRes("system_surface_container_highest_light", "M3 Light", android.R.color.system_surface_container_highest_light)

                addRes("system_primary_dark", "M3 Dark", android.R.color.system_primary_dark)
                addRes("system_on_primary_dark", "M3 Dark", android.R.color.system_on_primary_dark)
                addRes("system_primary_container_dark", "M3 Dark", android.R.color.system_primary_container_dark)
                addRes("system_on_primary_container_dark", "M3 Dark", android.R.color.system_on_primary_container_dark)
                addRes("system_secondary_container_dark", "M3 Dark", android.R.color.system_secondary_container_dark)
                addRes("system_on_secondary_container_dark", "M3 Dark", android.R.color.system_on_secondary_container_dark)
                addRes("system_tertiary_container_dark", "M3 Dark", android.R.color.system_tertiary_container_dark)
                addRes("system_surface_container_dark", "M3 Dark", android.R.color.system_surface_container_dark)
                addRes("system_surface_container_high_dark", "M3 Dark", android.R.color.system_surface_container_high_dark)
                addRes("system_surface_container_highest_dark", "M3 Dark", android.R.color.system_surface_container_highest_dark)
            }

            // 4) Key tonal palette steps (API 31+)
            val tonalSteps = listOf(
                "system_accent1_100" to android.R.color.system_accent1_100,
                "system_accent1_200" to android.R.color.system_accent1_200,
                "system_accent1_400" to android.R.color.system_accent1_400,
                "system_accent1_600" to android.R.color.system_accent1_600,
                "system_accent1_700" to android.R.color.system_accent1_700,
                "system_accent1_900" to android.R.color.system_accent1_900,
                "system_accent2_100" to android.R.color.system_accent2_100,
                "system_accent2_200" to android.R.color.system_accent2_200,
                "system_accent2_600" to android.R.color.system_accent2_600,
                "system_accent2_800" to android.R.color.system_accent2_800,
                "system_accent3_100" to android.R.color.system_accent3_100,
                "system_accent3_200" to android.R.color.system_accent3_200,
                "system_accent3_600" to android.R.color.system_accent3_600,
                "system_accent3_800" to android.R.color.system_accent3_800,
                "system_neutral1_50" to android.R.color.system_neutral1_50,
                "system_neutral1_200" to android.R.color.system_neutral1_200,
                "system_neutral1_700" to android.R.color.system_neutral1_700,
                "system_neutral1_900" to android.R.color.system_neutral1_900,
                "system_neutral2_100" to android.R.color.system_neutral2_100,
                "system_neutral2_400" to android.R.color.system_neutral2_400,
                "system_neutral2_700" to android.R.color.system_neutral2_700,
                "system_neutral2_900" to android.R.color.system_neutral2_900,
            )
            for ((label, resId) in tonalSteps) {
                addRes(label, "Tonal", resId)
            }
        }

        swatches = list
    }
}
