import 'package:flutter/material.dart';

import '../widgets/widget_settings/single_widget_settings_scaffold.dart';

/// Dedicated settings screen for the Coffee Picker home-screen widget.
class CoffeeWidgetSettingsPage extends StatelessWidget {
  final int? appWidgetId;

  const CoffeeWidgetSettingsPage({super.key, this.appWidgetId});

  @override
  Widget build(BuildContext context) {
    return SingleWidgetSettingsScaffold(
      title: 'Coffee Picker Widget',
      appWidgetId: appWidgetId,
      builder: (context, settings, updateSettings) => [
        SwitchListTile(
          title: const Text('Include custom recipes'),
          subtitle: const Text(
            'Include your custom recipes when spinning on the widget',
          ),
          value: settings.coffeeIncludeCustomRecipes,
          onChanged: (value) => updateSettings(
            settings.copyWith(coffeeIncludeCustomRecipes: value),
          ),
        ),
        SwitchListTile(
          title: const Text('Show recipe subtitle'),
          subtitle: const Text('Display recipe description on the result card'),
          value: settings.coffeeShowSubtitle,
          onChanged: (value) =>
              updateSettings(settings.copyWith(coffeeShowSubtitle: value)),
        ),
      ],
    );
  }
}
