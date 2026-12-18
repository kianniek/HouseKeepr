import 'package:flutter/material.dart';

import '../../../../core/widget_settings.dart';
import '../../../../generated/app_localizations.dart';
import '../widgets/widget_settings/single_widget_settings_scaffold.dart';

/// Dedicated settings screen for the Pill Reminder home-screen widget.
class PillWidgetSettingsPage extends StatelessWidget {
  final int? appWidgetId;

  const PillWidgetSettingsPage({super.key, this.appWidgetId});

  Future<void> _editPillTitle(
    BuildContext context,
    WidgetSettings settings,
    Future<void> Function(WidgetSettings next) updateSettings,
  ) async {
    final controller = TextEditingController(text: settings.pillWidgetTitle);
    final result = await showDialog<String>(
      context: context,
      builder: (ctx) {
        final l10n = AppLocalizations.of(ctx);
        return AlertDialog(
          title: Text(l10n.pillWidgetTitleLabel),
          content: TextField(
            controller: controller,
            decoration: InputDecoration(
              labelText: l10n.titleLabel,
              hintText: l10n.pillWidgetTitleHint,
            ),
            textCapitalization: TextCapitalization.sentences,
            autofocus: true,
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, controller.text.trim()),
              child: Text(l10n.save),
            ),
          ],
        );
      },
    );
    controller.dispose();
    if (result == null) return;
    await updateSettings(settings.copyWith(pillWidgetTitle: result));
  }

  @override
  Widget build(BuildContext context) {
    return SingleWidgetSettingsScaffold(
      title: 'Pill Reminder Widget',
      appWidgetId: appWidgetId,
      builder: (context, settings, updateSettings) {
        final l10n = AppLocalizations.of(context);
        return [
          SwitchListTile(
            title: Text(l10n.hideUnusedToggles),
            subtitle: Text(l10n.hideUnusedTogglesSubtitle),
            value: settings.pillHideUnusedToggles,
            onChanged: (value) =>
                updateSettings(settings.copyWith(pillHideUnusedToggles: value)),
          ),
          ListTile(
            title: Text(l10n.widgetTitleSetting),
            subtitle: Text(
              settings.pillWidgetTitle.isEmpty
                  ? l10n.hiddenLabel
                  : settings.pillWidgetTitle,
            ),
            trailing: const Icon(Icons.edit_outlined),
            onTap: () => _editPillTitle(context, settings, updateSettings),
          ),
          SwitchListTile(
            title: Text(l10n.showDoseCount),
            subtitle: Text(l10n.showDoseCountSubtitle),
            value: settings.pillShowDoseCount,
            onChanged: (value) =>
                updateSettings(settings.copyWith(pillShowDoseCount: value)),
          ),
        ];
      },
    );
  }
}
