import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:google_sign_in/google_sign_in.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/locale_provider.dart';
import '../../../../core/settings_repository.dart';
import '../../../../cubits/task_cubit.dart';
import '../../../../generated/app_localizations.dart';
import '../../../../home_screen.dart';
import '../../../../platform/health_keepr_bridge.dart';
import '../../../../repositories/local_medication_repository.dart';
import '../../../../repositories/task_repository.dart';
import '../../../../services/app_haptics.dart';
import '../../../../services/notification_service.dart';
import '../widgets/settings/settings_account_section.dart';
import '../widgets/settings/settings_diagnostics_section.dart';
import '../widgets/settings/settings_notifications_section.dart';
import '../widgets/settings/settings_preferences_section.dart';
import '../widgets/settings/settings_section_card.dart';
import 'new_years_fireworks_page.dart';

/// Settings page exposing account actions, UI preferences, notification
/// controls, and diagnostics. Changes are persisted via [SettingsRepository]
/// and applied immediately.
class SettingsPage extends StatefulWidget {
  const SettingsPage({super.key});

  @override
  State<SettingsPage> createState() => _SettingsPageState();
}

class _SettingsPageState extends State<SettingsPage> {
  SettingsRepository? _settings;
  bool _enabled = true;
  bool _tasksDigest = false;
  bool _tasksReminders = false;
  bool _tasksPileup = false;
  bool _medications = true;
  bool _household = true;
  bool _foodLogReminders = false;
  bool _useFloatingNav = true;
  bool _hapticsEnabled = true;
  TimeOfDay _start = const TimeOfDay(hour: 7, minute: 0);
  TimeOfDay _end = const TimeOfDay(hour: 17, minute: 0);
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _init();
  }

  Future<void> _init() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;
    final s = SettingsRepository(prefs);
    setState(() {
      _settings = s;
      _enabled = s.notificationsEnabled();
      _tasksDigest = s.taskDailyDigestEnabled(respectMaster: false);
      _tasksReminders = s.taskRemindersEnabled(respectMaster: false);
      _tasksPileup = s.taskPileupNudgeEnabled(respectMaster: false);
      _medications = s.medicationNotificationsEnabled(respectMaster: false);
      _household = s.householdNotificationsEnabled(respectMaster: false);
      _foodLogReminders = s.foodLogRemindersEnabled(respectMaster: false);
      _useFloatingNav = s.useFloatingNav();
      _hapticsEnabled = s.hapticsEnabled();
      _start = s.notificationStart();
      _end = s.notificationEnd();
      _loading = false;
    });
  }

  Future<void> _rescheduleNotifications() async {
    final s = _settings;
    if (s == null || !mounted) return;
    final taskCubit = context.read<TaskCubit?>();
    final tasks = taskCubit?.state.tasks ?? TaskRepository(s.prefs).loadTasks();
    await NotificationService.instance.syncTaskNotifications(
      tasks: tasks,
      settings: s,
    );
  }

  Future<void> _syncMedicationNotifications() async {
    final s = _settings;
    if (s == null) return;
    if (s.medicationNotificationsEnabled()) {
      final repo = LocalMedicationRepository(prefs: s.prefs);
      final meds = await repo.getMedications();
      await NotificationService.instance.rescheduleAllMedications(meds);
    } else {
      await NotificationService.instance.cancelAllMedicationReminders();
    }
  }

  Future<void> _pickStart() async {
    final t = await showTimePicker(context: context, initialTime: _start);
    if (!mounted || t == null) return;
    setState(() => _start = t);
    await _settings?.setNotificationStart(t);
    await _rescheduleNotifications();
  }

  Future<void> _pickEnd() async {
    final t = await showTimePicker(context: context, initialTime: _end);
    if (!mounted || t == null) return;
    setState(() => _end = t);
    await _settings?.setNotificationEnd(t);
    await _rescheduleNotifications();
  }

  Future<void> _toggleEnabled(bool v) async {
    setState(() => _enabled = v);
    await _settings?.setNotificationsEnabled(v);
    await _rescheduleNotifications();
    await _syncMedicationNotifications();
    await _syncFoodLogReminders();
  }

  Future<void> _toggleTasksDigest(bool v) async {
    setState(() => _tasksDigest = v);
    await _settings?.setTaskDailyDigestEnabled(v);
    await _rescheduleNotifications();
  }

  Future<void> _toggleTasksReminders(bool v) async {
    setState(() => _tasksReminders = v);
    await _settings?.setTaskRemindersEnabled(v);
    if (!v) {
      await NotificationService.instance.cancelAllTaskReminders();
    } else {
      await _rescheduleNotifications();
    }
  }

  Future<void> _toggleTasksPileup(bool v) async {
    setState(() => _tasksPileup = v);
    await _settings?.setTaskPileupNudgeEnabled(v);
    await _rescheduleNotifications();
  }

  Future<void> _toggleMedications(bool v) async {
    setState(() => _medications = v);
    await _settings?.setMedicationNotificationsEnabled(v);
    await _syncMedicationNotifications();
  }

  Future<void> _toggleHousehold(bool v) async {
    setState(() => _household = v);
    await _settings?.setHouseholdNotificationsEnabled(v);
  }

  Future<void> _syncFoodLogReminders() async {
    final s = _settings;
    if (s == null) return;
    if (!s.foodLogRemindersEnabled()) {
      await NotificationService.instance.cancelAllFoodReminders();
      return;
    }
    await syncFoodRemindersFromStore(NotificationService.instance);
  }

  Future<void> _toggleFoodLogReminders(bool v) async {
    setState(() => _foodLogReminders = v);
    await _settings?.setFoodLogRemindersEnabled(v);
    await _syncFoodLogReminders();
  }

  Future<void> _toggleFloatingNav(bool v) async {
    setState(() => _useFloatingNav = v);
    await _settings?.setUseFloatingNav(v);
    // Notify HomeScreen immediately so the nav style switches in real time.
    HomeScreen.floatingNavNotifier.value = v;
  }

  Future<void> _toggleHaptics(bool v) async {
    setState(() => _hapticsEnabled = v);
    await AppHaptics.instance.setEnabled(v, prefsOverride: _settings?.prefs);
    if (v) {
      AppHaptics.instance.toggleOn();
    }
  }

  Future<void> _onLocaleChanged(Locale? locale) async {
    await LocaleProvider.instance.setLocale(locale);
  }

  Future<void> _confirmLogout() async {
    final l10n = AppLocalizations.of(context);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(l10n.logout),
        content: Text(l10n.logoutConfirmation),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: Text(l10n.cancel),
          ),
          TextButton(
            style: TextButton.styleFrom(
              foregroundColor: Theme.of(dialogCtx).colorScheme.error,
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: Text(l10n.logout),
          ),
        ],
      ),
    );

    if (confirmed != true || !mounted) return;

    try {
      final navigator = Navigator.of(context);
      await fb.FirebaseAuth.instance.signOut();
      try {
        await GoogleSignIn().signOut();
      } catch (_) {}
      if (!mounted) return;
      navigator.popUntil((route) => route.isFirst);
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.maybeOf(
        context,
      )?.showSnackBar(SnackBar(content: Text(l10n.failedToLogout('$e'))));
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);

    if (_loading) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.settingsTitle),
        actions: [
          IconButton(
            key: const Key('settings_fireworks_button'),
            tooltip: 'New Year Fireworks',
            icon: const Icon(Icons.auto_awesome),
            iconSize: 20,
            onPressed: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const NewYearsFireworksPage(),
                ),
              );
            },
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          12,
          16,
          24 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          SettingsSectionHeader(title: l10n.accountSection),
          SettingsAccountSection(onLogout: _confirmLogout),
          const SizedBox(height: 20),
          SettingsSectionHeader(title: l10n.preferencesSection),
          SettingsPreferencesSection(
            useFloatingNav: _useFloatingNav,
            hapticsEnabled: _hapticsEnabled,
            onLocaleChanged: _onLocaleChanged,
            onFloatingNavChanged: _toggleFloatingNav,
            onHapticsChanged: _toggleHaptics,
          ),
          const SizedBox(height: 20),
          SettingsSectionHeader(title: l10n.notificationsSection),
          SettingsNotificationsSection(
            enabled: _enabled,
            tasksDigest: _tasksDigest,
            tasksReminders: _tasksReminders,
            tasksPileup: _tasksPileup,
            medications: _medications,
            household: _household,
            foodLogReminders: _foodLogReminders,
            start: _start,
            end: _end,
            onEnabledChanged: _toggleEnabled,
            onPickStart: _pickStart,
            onPickEnd: _pickEnd,
            onTasksDigestChanged: _toggleTasksDigest,
            onTasksRemindersChanged: _toggleTasksReminders,
            onTasksPileupChanged: _toggleTasksPileup,
            onMedicationsChanged: _toggleMedications,
            onHouseholdChanged: _toggleHousehold,
            onFoodLogRemindersChanged: _toggleFoodLogReminders,
          ),
          const SizedBox(height: 20),
          const SettingsDiagnosticsSection(),
        ],
      ),
    );
  }
}
