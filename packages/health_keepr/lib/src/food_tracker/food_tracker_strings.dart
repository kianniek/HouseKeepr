import 'package:flutter/widgets.dart';

/// Centralized user-facing display strings for the Food Tracker mini-app.
///
/// Update [moduleName] here to rename visible UI and notification labels
/// without altering persisted storage keys, channel IDs, or package imports.
///
/// When renaming, also update:
/// - android/wear/src/main/res/values/strings.xml (food_tracker_module_name)
class FoodTrackerStrings {
  const FoodTrackerStrings._();

  /// Display name shown in the hub, tools library, app bar, and notifications.
  static const String moduleName = 'Food Trackr';
}

/// Lightweight EN/NL localization helper for Food Trackr UI labels.
class FoodTrackerL10n {
  const FoodTrackerL10n({required this.isDutch});

  factory FoodTrackerL10n.of(BuildContext context) {
    final code = Localizations.maybeLocaleOf(context)?.languageCode ?? 'en';
    return FoodTrackerL10n(isDutch: code.toLowerCase() == 'nl');
  }

  final bool isDutch;

  String get snapFood => isDutch ? 'Scan eten' : 'Snap Food';
  String get manualAdd => isDutch ? 'Handmatig' : 'Manual Add';
  String get scanBarcode => isDutch ? 'Barcode scannen' : 'Scan Barcode';
  String get quickLogHint => isDutch
      ? 'Snel loggen bv. "200g kip en rijst"...'
      : 'Quick log e.g. "200g chicken and rice"...';
  String get quickKcal => isDutch ? 'Snel kcal' : 'Quick kcal';
  String get copyYesterday => isDutch ? 'Kopieer gisteren' : 'Copy yesterday';
  String get saveTemplate => isDutch ? 'Opslaan als template' : 'Save template';
  String get templates => isDutch ? 'Maaltijdtemplates' : 'Templates';
  String get trends => isDutch ? 'Trends' : 'Trends';
  String get hydrationTitle =>
      isDutch ? 'Hydratatie & Cafeïne' : 'Hydration & Caffeine';
  String get noItemsLogged =>
      isDutch ? 'Nog geen items gelogd' : 'No items logged';
  String get fiber => isDutch ? 'Vezels' : 'Fiber';
  String get sugar => isDutch ? 'Suikers' : 'Sugar';
  String get sodium => isDutch ? 'Natrium' : 'Sodium';
  String get recognitionSettings =>
      isDutch ? 'Herkenning & Cloud-opzoeken' : 'Recognition & Cloud Lookup';
  String get dataExportBackup =>
      isDutch ? 'Gegevensexport & Back-up' : 'Data Export & Backup';
}
