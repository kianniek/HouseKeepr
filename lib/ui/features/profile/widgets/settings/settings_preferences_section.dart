import 'package:flutter/material.dart';

import '../../../../../core/locale_provider.dart';
import '../../../../../generated/app_localizations.dart';
import '../../../../../services/theme_controller.dart';
import '../../../../common/app_theme.dart';
import '../../../../common/widgets/theme_picker_sheet.dart';
import '../../pages/widget_settings_page.dart';
import 'settings_section_card.dart';

class SettingsPreferencesSection extends StatelessWidget {
  final bool useFloatingNav;
  final bool hapticsEnabled;
  final ValueChanged<Locale?> onLocaleChanged;
  final ValueChanged<bool> onFloatingNavChanged;
  final ValueChanged<bool> onHapticsChanged;

  const SettingsPreferencesSection({
    super.key,
    required this.useFloatingNav,
    required this.hapticsEnabled,
    required this.onLocaleChanged,
    required this.onFloatingNavChanged,
    required this.onHapticsChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SettingsCard(
      children: [
        ListenableBuilder(
          listenable: LocaleProvider.instance,
          builder: (context, _) {
            final currentLocale = LocaleProvider.instance.locale;
            final selectedLocale =
                (currentLocale != null &&
                    LocaleProvider.supportedLocales.contains(currentLocale))
                ? currentLocale
                : null;
            return ListTile(
              leading: const Icon(Icons.language),
              title: Text(l10n.language),
              trailing: DropdownButton<Locale?>(
                value: selectedLocale,
                underline: const SizedBox.shrink(),
                items: [
                  DropdownMenuItem<Locale?>(
                    value: null,
                    child: Text(l10n.languageSystemDefault),
                  ),
                  DropdownMenuItem<Locale?>(
                    value: const Locale('en'),
                    child: Text(l10n.languageEnglish),
                  ),
                  DropdownMenuItem<Locale?>(
                    value: const Locale('nl'),
                    child: Text(l10n.languageDutch),
                  ),
                ],
                onChanged: onLocaleChanged,
              ),
            );
          },
        ),
        ListenableBuilder(
          listenable: ThemeController.instance,
          builder: (context, _) {
            final controller = ThemeController.instance;
            final scheme = Theme.of(context).brightness == Brightness.dark
                ? controller.darkScheme
                : controller.lightScheme;
            final subtitle = controller.currentTheme == AppThemeType.dynamic
                ? l10n.themeDynamic
                : controller.currentTheme.label;
            return ListTile(
              leading: const Icon(Icons.palette_outlined),
              title: Text(l10n.themeTitle),
              subtitle: Text(subtitle),
              trailing: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ThemePreviewRow(scheme: scheme),
                  const SizedBox(width: 4),
                  const Icon(Icons.chevron_right),
                ],
              ),
              onTap: () => showThemePickerSheet(context),
            );
          },
        ),
        SwitchListTile(
          secondary: const Icon(Icons.dock_outlined),
          title: Text(l10n.floatingNavTitle),
          subtitle: Text(l10n.floatingNavSubtitle),
          value: useFloatingNav,
          onChanged: onFloatingNavChanged,
        ),
        SwitchListTile(
          secondary: const Icon(Icons.vibration_outlined),
          title: Text(l10n.hapticsTitle),
          subtitle: Text(l10n.hapticsSubtitle),
          value: hapticsEnabled,
          onChanged: onHapticsChanged,
        ),
        ListTile(
          leading: const Icon(Icons.widgets_outlined),
          title: Text(l10n.homeScreenWidgetsTitle),
          subtitle: Text(l10n.homeScreenWidgetsSubtitle),
          trailing: const Icon(Icons.chevron_right),
          onTap: () {
            Navigator.of(context).push(
              MaterialPageRoute(builder: (_) => const WidgetSettingsPage()),
            );
          },
        ),
      ],
    );
  }
}
