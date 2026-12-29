import 'package:flutter/material.dart';
import 'package:health_keepr/health_keepr.dart';

import '../../../../../core/extensions.dart';
import '../../../../../generated/app_localizations.dart';
import 'settings_section_card.dart';

// NOTE FOR FUTURE NOTIFICATIONS:
// Any new notification channels added here must default to opt-in (false)
// in SettingsRepository, with a one-time contextual prompt when the user
// uses that feature while its notifications are disabled.
class SettingsNotificationsSection extends StatelessWidget {
  final bool enabled;
  final bool tasksDigest;
  final bool tasksReminders;
  final bool tasksPileup;
  final bool medications;
  final bool household;
  final bool foodLogReminders;
  final TimeOfDay start;
  final TimeOfDay end;
  final ValueChanged<bool> onEnabledChanged;
  final VoidCallback onPickStart;
  final VoidCallback onPickEnd;
  final ValueChanged<bool> onTasksDigestChanged;
  final ValueChanged<bool> onTasksRemindersChanged;
  final ValueChanged<bool> onTasksPileupChanged;
  final ValueChanged<bool> onMedicationsChanged;
  final ValueChanged<bool> onHouseholdChanged;
  final ValueChanged<bool>? onFoodLogRemindersChanged;

  const SettingsNotificationsSection({
    super.key,
    required this.enabled,
    required this.tasksDigest,
    required this.tasksReminders,
    required this.tasksPileup,
    required this.medications,
    required this.household,
    this.foodLogReminders = false,
    required this.start,
    required this.end,
    required this.onEnabledChanged,
    required this.onPickStart,
    required this.onPickEnd,
    required this.onTasksDigestChanged,
    required this.onTasksRemindersChanged,
    required this.onTasksPileupChanged,
    required this.onMedicationsChanged,
    required this.onHouseholdChanged,
    this.onFoodLogRemindersChanged,
  });

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return SettingsCard(
      children: [
        SwitchListTile(
          secondary: const Icon(Icons.notifications_outlined),
          title: Text(l10n.allNotificationsTitle),
          subtitle: Text(l10n.allNotificationsSubtitle),
          value: enabled,
          onChanged: onEnabledChanged,
        ),
        ListTile(
          enabled: enabled,
          leading: const Icon(Icons.wb_sunny_outlined),
          title: Text(l10n.morningBriefing),
          subtitle: Text(formatTimeWithSystemDefault(start, context)),
          trailing: const Icon(Icons.access_time),
          onTap: enabled ? onPickStart : null,
        ),
        ListTile(
          enabled: enabled,
          leading: const Icon(Icons.nights_stay_outlined),
          title: Text(l10n.eveningCheckIn),
          subtitle: Text(formatTimeWithSystemDefault(end, context)),
          trailing: const Icon(Icons.access_time),
          onTap: enabled ? onPickEnd : null,
        ),
        ExpansionTile(
          shape: const Border(),
          collapsedShape: const Border(),
          leading: const Icon(Icons.tune_outlined),
          title: Text(l10n.appChannels),
          initiallyExpanded: enabled,
          children: [
            const Divider(height: 1, indent: 56),
            SwitchListTile(
              secondary: const Icon(Icons.wb_twilight_outlined),
              title: Text(l10n.notifTasksDigestTitle),
              subtitle: Text(l10n.notifTasksDigestSubtitle),
              value: tasksDigest,
              onChanged: enabled ? onTasksDigestChanged : null,
            ),
            const Divider(height: 1, indent: 56),
            SwitchListTile(
              secondary: const Icon(Icons.alarm_outlined),
              title: Text(l10n.notifTasksRemindersTitle),
              subtitle: Text(l10n.notifTasksRemindersSubtitle),
              value: tasksReminders,
              onChanged: enabled ? onTasksRemindersChanged : null,
            ),
            const Divider(height: 1, indent: 56),
            SwitchListTile(
              secondary: const Icon(Icons.auto_awesome_outlined),
              title: Text(l10n.notifTasksPileupTitle),
              subtitle: Text(l10n.notifTasksPileupSubtitle),
              value: tasksPileup,
              onChanged: enabled ? onTasksPileupChanged : null,
            ),
            const Divider(height: 1, indent: 56),
            SwitchListTile(
              secondary: const Icon(Icons.medication_outlined),
              title: Text(l10n.notifMedicationsTitle),
              subtitle: Text(l10n.notifMedicationsSubtitle),
              value: medications,
              onChanged: enabled ? onMedicationsChanged : null,
            ),
            const Divider(height: 1, indent: 56),
            SwitchListTile(
              secondary: const Icon(Icons.people_outline),
              title: Text(l10n.notifHouseholdTitle),
              subtitle: Text(l10n.notifHouseholdSubtitle),
              value: household,
              onChanged: enabled ? onHouseholdChanged : null,
            ),
            const Divider(height: 1, indent: 56),
            SwitchListTile(
              secondary: const Icon(Icons.restaurant_outlined),
              title: const Text('Food log reminders'),
              subtitle: const Text(
                'Daily meal-time reminders in ${FoodTrackerStrings.moduleName}',
              ),
              value: foodLogReminders,
              onChanged: enabled ? onFoodLogRemindersChanged : null,
            ),
          ],
        ),
      ],
    );
  }
}
