import 'package:flutter/material.dart';

/// Semantic colors and layout constants from the HouseKeepr FoodSnap design system.
abstract final class FoodSnapTheme {
  static const Color success = Color(0xFF6EE7B7);
  static const Color warning = Color(0xFFFCD34D);
  static const Color macroCarb = Color(0xFF7EB5FF);
  static const Color macroFat = Color(0xFFFF8A80);
  static const Color macroProtein = Color(0xFFFFD573);

  static const double cardRadius = 20.0;
  static const double rowRadius = 12.0;

  static Color statusColorForDark(Color color, Brightness brightness) {
    if (brightness == Brightness.dark) return color;
    // Deepen pastel dark-mode hues slightly for legibility on light surfaces.
    final hsl = HSLColor.fromColor(color);
    return hsl
        .withLightness((hsl.lightness * 0.58).clamp(0.22, 0.45))
        .toColor();
  }

  static BoxDecoration cardDecoration(
    ColorScheme colorScheme, {
    bool elevated = false,
  }) {
    return BoxDecoration(
      color: elevated
          ? colorScheme.surfaceContainer
          : colorScheme.surfaceContainerLow,
      borderRadius: BorderRadius.circular(cardRadius),
      border: Border.all(
        color: colorScheme.outlineVariant.withValues(alpha: 0.7),
      ),
    );
  }
}
