import 'package:flutter/material.dart';

import '../../../../generated/app_localizations.dart';
import '../widgets/widget_settings/single_widget_settings_scaffold.dart';

/// Dedicated settings screen for the Shopping List home-screen widget.
class ShoppingWidgetSettingsPage extends StatelessWidget {
  final int? appWidgetId;

  const ShoppingWidgetSettingsPage({super.key, this.appWidgetId});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SingleWidgetSettingsScaffold(
      title: l10n.shoppingListWidgetTitle,
      appWidgetId: appWidgetId,
      builder: (context, settings, updateSettings) => [
        SwitchListTile(
          title: Text(l10n.hideCheckedItems),
          subtitle: Text(l10n.hideCheckedItemsSubtitle),
          value: settings.shoppingHideChecked,
          onChanged: (value) =>
              updateSettings(settings.copyWith(shoppingHideChecked: value)),
        ),
        SwitchListTile(
          title: Text(l10n.showItemCount),
          subtitle: Text(l10n.showItemCountSubtitle),
          value: settings.shoppingShowItemCount,
          onChanged: (value) =>
              updateSettings(settings.copyWith(shoppingShowItemCount: value)),
        ),
      ],
    );
  }
}
