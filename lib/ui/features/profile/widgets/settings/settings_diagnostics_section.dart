import 'package:flutter/material.dart';

import '../../../../../generated/app_localizations.dart';
import '../../../../../services/notification_service.dart';
import 'settings_section_card.dart';

class SettingsDiagnosticsSection extends StatelessWidget {
  const SettingsDiagnosticsSection({super.key});

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SettingsCard(
      children: [
        ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          leading: const Icon(Icons.bug_report_outlined),
          title: Text(l10n.diagnostics),
          children: [
            const Divider(height: 1, indent: 56),
            ListTile(
              leading: const Icon(Icons.notifications_active_outlined),
              title: Text(l10n.testNotification),
              subtitle: Text(l10n.testNotificationSubtitle),
              onTap: () async {
                await NotificationService.instance.showTestNotification();
              },
            ),
          ],
        ),
      ],
    );
  }
}
