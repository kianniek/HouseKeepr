import 'package:flutter/material.dart';

import '../widgets/widget_settings/widget_theme_section.dart';
import 'coffee_widget_settings_page.dart';
import 'pill_widget_settings_page.dart';
import 'shopping_widget_settings_page.dart';
import 'weather_widget_settings_page.dart';

/// Hub screen listing each home-screen widget and opening its dedicated settings.
class WidgetSettingsPage extends StatelessWidget {
  final int? appWidgetId;

  const WidgetSettingsPage({super.key, this.appWidgetId});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Home Screen Widgets')),
      body: ListView(
        children: [
          const WidgetThemeSection(),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.medication_outlined),
            title: const Text('Pill Reminder Widget'),
            subtitle: const Text(
              'Hide unused toggles, customize title & dose counts',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    PillWidgetSettingsPage(appWidgetId: appWidgetId),
              ),
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.shopping_cart_outlined),
            title: const Text('Shopping List Widget'),
            subtitle: const Text(
              'Hide checked items & toggle compact item count',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    ShoppingWidgetSettingsPage(appWidgetId: appWidgetId),
              ),
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.coffee_outlined),
            title: const Text('Coffee Picker Widget'),
            subtitle: const Text(
              'Custom recipe pool & recipe subtitle visibility',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    CoffeeWidgetSettingsPage(appWidgetId: appWidgetId),
              ),
            ),
          ),
          const Divider(height: 1),
          ListTile(
            leading: const Icon(Icons.wb_sunny_outlined),
            title: const Text('Weather Widget'),
            subtitle: const Text(
              'City selection & responsive forecast layouts (2×1 to 4×4)',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) =>
                    WeatherWidgetSettingsPage(appWidgetId: appWidgetId),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
