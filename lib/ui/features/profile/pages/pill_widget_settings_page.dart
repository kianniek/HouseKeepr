import 'package:flutter/material.dart';

import '../../../../core/widget_settings.dart';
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
      builder: (ctx) => AlertDialog(
        title: const Text('Pill Widget Title'),
        content: TextField(
          controller: controller,
          decoration: const InputDecoration(
            labelText: 'Title',
            hintText: 'Leave empty to hide header',
          ),
          textCapitalization: TextCapitalization.sentences,
          autofocus: true,
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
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
      builder: (context, settings, updateSettings) => [
        SwitchListTile(
          title: const Text('Hide unused toggles'),
          subtitle: const Text(
            'Only show Daytime or Evening when doses are scheduled for that slot',
          ),
          value: settings.pillHideUnusedToggles,
          onChanged: (value) =>
              updateSettings(settings.copyWith(pillHideUnusedToggles: value)),
        ),
        ListTile(
          title: const Text('Widget title'),
          subtitle: Text(
            settings.pillWidgetTitle.isEmpty
                ? 'Hidden'
                : settings.pillWidgetTitle,
          ),
          trailing: const Icon(Icons.edit_outlined),
          onTap: () => _editPillTitle(context, settings, updateSettings),
        ),
        SwitchListTile(
          title: const Text('Show dose count'),
          subtitle: const Text(
            'Display scheduled dose count next to each switch',
          ),
          value: settings.pillShowDoseCount,
          onChanged: (value) =>
              updateSettings(settings.copyWith(pillShowDoseCount: value)),
        ),
      ],
    );
  }
}
