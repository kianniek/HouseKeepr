package com.kianhamidi.housekeepr.wear.theme

import androidx.compose.runtime.Composable
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.text.TextStyle
import androidx.wear.compose.material3.ColorScheme
import androidx.wear.compose.material3.MaterialTheme

/**
 * Module-specific accent tokens aligned with Stitch Wear OS mockups & HouseKeepr mobile themes.
 */
object HouseKeeprWearColors {
    // Core OLED Canvas & Surfaces
    val Background = Color(0xFF000000)
    val SurfaceContainerLow = Color(0xFF131316)
    val SurfaceContainer = Color(0xFF1B1B1F)
    val SurfaceContainerHigh = Color(0xFF25262B)
    val OnSurface = Color(0xFFF4F4F6)
    val OnSurfaceVariant = Color(0xFFC7C6CA)
    val Outline = Color(0xFF8E9099)
    val OutlineVariant = Color(0xFF44464F)
    val Error = Color(0xFFF2B8B5)
    val OnError = Color(0xFF601410)
    val ErrorContainer = Color(0xFFBA1A1A)
    val OnErrorContainer = Color(0xFFFFDAD6)

    // Shopping List (Teal)
    val ShoppingPrimary = Color(0xFF80CBC4)
    val ShoppingPrimaryDim = Color(0xFF4DB6AC)
    val ShoppingOnPrimary = Color(0xFF00332C)
    val ShoppingContainer = Color(0xFF004D40)
    val ShoppingOnContainer = Color(0xFFA7F3EC)

    // OpenGym (Burnt Orange)
    val OpenGymPrimary = Color(0xFFFF8A50)
    val OpenGymOnPrimary = Color(0xFF2B0D00)
    val OpenGymContainer = Color(0xFFC65102)
    val OpenGymOnContainer = Color(0xFFFFEDE5)

    // Coffee Picker (Warm Crema & Layers)
    val CoffeeCrema = Color(0xFFD7B899)
    val CoffeeOnCrema = Color(0xFF2C1B0E)
    val CoffeeEspresso = Color(0xFF3E2723)
    val CoffeeMilk = Color(0xFFFFF3E0)
    val CoffeeFoam = Color(0xFFECEFF1)
    val CoffeeCocoa = Color(0xFF6D4C41)

    // Food Tracker (Emerald / Macro Accents)
    val FoodEmerald = Color(0xFF6EE7B7)
    val FoodOnEmerald = Color(0xFF003824)
    val FoodContainer = Color(0xFF064E3B)
    val FoodAmber = Color(0xFFFCD34D)
    val FoodProtein = Color(0xFFFFD573)
    val FoodCarbs = Color(0xFF7EB5FF)
    val FoodFat = Color(0xFFFF8A80)
    val FoodOverTarget = Color(0xFFFF8A80)
}

private val HouseKeeprDarkColorScheme = ColorScheme(
    primary = HouseKeeprWearColors.ShoppingPrimary,
    primaryDim = HouseKeeprWearColors.ShoppingPrimaryDim,
    primaryContainer = HouseKeeprWearColors.ShoppingContainer,
    onPrimary = HouseKeeprWearColors.ShoppingOnPrimary,
    onPrimaryContainer = HouseKeeprWearColors.ShoppingOnContainer,
    secondary = HouseKeeprWearColors.OpenGymPrimary,
    secondaryDim = HouseKeeprWearColors.OpenGymContainer,
    secondaryContainer = HouseKeeprWearColors.OpenGymContainer,
    onSecondary = HouseKeeprWearColors.OpenGymOnPrimary,
    onSecondaryContainer = HouseKeeprWearColors.OpenGymOnContainer,
    tertiary = HouseKeeprWearColors.FoodEmerald,
    tertiaryDim = HouseKeeprWearColors.FoodContainer,
    tertiaryContainer = HouseKeeprWearColors.FoodContainer,
    onTertiary = HouseKeeprWearColors.FoodOnEmerald,
    onTertiaryContainer = HouseKeeprWearColors.FoodEmerald,
    surfaceContainerLow = HouseKeeprWearColors.SurfaceContainerLow,
    surfaceContainer = HouseKeeprWearColors.SurfaceContainer,
    surfaceContainerHigh = HouseKeeprWearColors.SurfaceContainerHigh,
    onSurface = HouseKeeprWearColors.OnSurface,
    onSurfaceVariant = HouseKeeprWearColors.OnSurfaceVariant,
    outline = HouseKeeprWearColors.Outline,
    outlineVariant = HouseKeeprWearColors.OutlineVariant,
    background = HouseKeeprWearColors.Background,
    onBackground = HouseKeeprWearColors.OnSurface,
    error = HouseKeeprWearColors.Error,
    onError = HouseKeeprWearColors.OnError,
    errorContainer = HouseKeeprWearColors.ErrorContainer,
    onErrorContainer = HouseKeeprWearColors.OnErrorContainer,
)

/**
 * Ensures tabular (monospaced) digits so live ticking timers & counters never jitter horizontally.
 */
fun TextStyle.tabular(): TextStyle = copy(fontFeatureSettings = "tnum")

@Composable
fun HouseKeeprWearTheme(
    content: @Composable () -> Unit,
) {
    MaterialTheme(
        colorScheme = HouseKeeprDarkColorScheme,
        content = content,
    )
}
