import 'package:flutter/material.dart';

/// Centralized Design Tokens generated from `docs/design-specs/tokens.json`.
///
/// Every token corresponds to a specification ID in
/// `docs/design-specs/01-design-tokens.md` and `02-global-layout-responsive.md`.
/// Prefer these constants over raw numeric literals in `lib/ui/`.

/// `[TOK-01]`..`[TOK-03]` Grid & scaling constants.
abstract final class AppGrid {
  /// `[TOK-01]` Base spatial unit (4dp / 4px).
  static const double baseUnit = 4.0;

  /// `[TOK-02]` Macro rhythm unit (8dp / 8px).
  static const double rhythmUnit = 8.0;

  /// `[TOK-03]` Minimum & maximum supported text scale factors.
  static const double minTextScale = 1.0;
  static const double maxTextScale = 2.0;
}

/// `[SP-01]`..`[SP-08]` Spacing & padding scale.
abstract final class AppSpacing {
  /// `[SP-01]` Micro gap (4dp).
  static const double micro = 4.0;

  /// `[SP-02]` Inline icon-to-text & chip gap (8dp).
  static const double inline = 8.0;

  /// `[SP-03]` Compact padding / form field vertical gap (12dp).
  static const double compact = 12.0;

  /// `[SP-04]` Standard card internal padding & compact screen margin (16dp).
  static const double card = 16.0;

  /// `[SP-05]` Modal sheet & dialog inset (20dp).
  static const double section = 20.0;

  /// `[SP-06]` Wide screen margin & major section rhythm (24dp).
  static const double gutter = 24.0;

  /// `[SP-07]` Hero vertical separation & empty-state inset (32dp).
  static const double stackLg = 32.0;

  /// `[SP-08]` Minimum safe-area offset fallback (16dp).
  static const double safeAreaMin = 16.0;
}

/// `[SZ-01]`..`[SZ-08]` Sizing, icons, touch targets, and container widths.
abstract final class AppSizing {
  /// `[SZ-01]` / `[SZ-MIN-TAP]` Minimum interactive touch target (48dp).
  static const double minTapTarget = 48.0;

  /// `[SZ-01]` Minimum Web pointer hit target (44px).
  static const double minWebPointerTarget = 44.0;

  // `[SZ-02]` Icon sizes.
  static const double iconXs = 16.0;
  static const double iconSm = 20.0;
  static const double iconMd = 24.0;
  static const double iconLg = 28.0;
  static const double iconHero = 64.0;

  // `[SZ-03]` Control heights.
  static const double controlSm = 40.0;
  static const double controlMd = 48.0;
  static const double controlLg = 56.0;

  // `[SZ-04]` Top bar heights.
  static const double topBarAndroid = 56.0;
  static const double topBarWeb = 64.0;

  // `[SZ-05]` Navigation chrome dimensions.
  static const double floatingNavHeight = 64.0;
  static const double floatingNavMaxWidth = 400.0;
  static const double floatingNavIndicatorInset = 6.0;
  static const double classicNavBarHeight = 80.0;
  static const double navRailWidth = 80.0;
  static const double navRailExtendedWidth = 220.0;

  // `[SZ-06]` Avatar diameters.
  static const double avatarSm = 24.0;
  static const double avatarMd = 32.0;
  static const double avatarLg = 48.0;
  static const double avatarXl = 80.0;

  // `[SZ-07]` Max content container widths.
  static const double maxContentForm = 640.0;
  static const double maxContentList = 840.0;
  static const double maxContentGrid = 1120.0;

  // `[SZ-08]` Modal & dialog bounds.
  static const double dialogMinWidth = 280.0;
  static const double dialogMaxWidth = 480.0;
  static const double sheetMaxWidth = 640.0;
}

/// `[RD-01]`..`[RD-05]` Standardized border radii.
abstract final class AppRadii {
  /// `[RD-01]` Square / full-bleed (0).
  static const double none = 0.0;

  /// `[RD-02]` Controls, inputs, buttons, dialogs, toasts (12).
  static const double control = 12.0;

  /// `[RD-02.badgeHalf]` Compact inline badges (6).
  static const double badge = 6.0;

  /// `[RD-03]` Primary cards across Dashboard, Tasks, Tools, Settings (20).
  static const double card = 20.0;

  /// `[RD-03.sheetTop]` Modal bottom sheet top corners (24).
  static const double sheetTop = 24.0;

  /// `[RD-04]` Floating pill nav, filter chips, quantity pills (32).
  static const double pill = 32.0;

  /// `[RD-04.indicator]` Floating pill inner active indicator (25).
  static const double pillIndicator = 25.0;

  /// `[RD-05]` Circular / stadium (9999).
  static const double full = 9999.0;

  static const BorderRadius cardBorderRadius = BorderRadius.all(
    Radius.circular(card),
  );
  static const BorderRadius controlBorderRadius = BorderRadius.all(
    Radius.circular(control),
  );
  static const BorderRadius badgeBorderRadius = BorderRadius.all(
    Radius.circular(badge),
  );
  static const BorderRadius pillBorderRadius = BorderRadius.all(
    Radius.circular(pill),
  );
}

/// `[EL-01]`..`[EL-04]` Elevation, border width & focus ring constants.
abstract final class AppElevation {
  static const double hairlineBorder = 1.0;
  static const double focusRingWidth = 2.0;
  static const double flat = 0.0;
  static const double raised = 2.0;
  static const double overlay = 6.0;
  static const double glassBlurSigma = 10.0;
}

/// `[BP-01]`..`[BP-04]` Responsive viewport thresholds.
abstract final class AppBreakpoints {
  /// `< 640`: Compact (`[BP-01]`); `>= 640`: Medium (`[BP-02]`).
  static const double medium = 640.0;

  /// `>= 1024`: Expanded (`[BP-03]`).
  static const double expanded = 1024.0;

  /// `>= 1440`: Ultra-Wide (`[BP-04]`).
  static const double ultraWide = 1440.0;
}
