import 'package:flutter/material.dart';

import '../widgets/widget_settings/single_widget_settings_scaffold.dart';

/// Dedicated settings screen for the Shopping List home-screen widget.
class ShoppingWidgetSettingsPage extends StatelessWidget {
  final int? appWidgetId;

  const ShoppingWidgetSettingsPage({super.key, this.appWidgetId});

  @override
  Widget build(BuildContext context) {
    return SingleWidgetSettingsScaffold(
      title: 'Shopping List Widget',
      appWidgetId: appWidgetId,
      builder: (context, settings, updateSettings) => [
        SwitchListTile(
          title: const Text('Hide checked items'),
          subtitle: const Text('Only show unchecked items on the home screen'),
          value: settings.shoppingHideChecked,
          onChanged: (value) =>
              updateSettings(settings.copyWith(shoppingHideChecked: value)),
        ),
        SwitchListTile(
          title: const Text('Show item count'),
          subtitle: const Text(
            'Display remaining item count on compact widgets',
          ),
          value: settings.shoppingShowItemCount,
          onChanged: (value) =>
              updateSettings(settings.copyWith(shoppingShowItemCount: value)),
        ),
      ],
    );
  }
}
