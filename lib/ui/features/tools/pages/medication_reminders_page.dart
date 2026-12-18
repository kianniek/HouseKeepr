import 'package:flutter/material.dart';
import 'package:housekeepr/generated/app_localizations.dart';
import 'package:housekeepr/models/medication.dart';
import 'package:housekeepr/repositories/local_medication_repository.dart';
import 'package:housekeepr/services/app_haptics.dart';
import 'package:housekeepr/services/notification_service.dart';
import 'package:housekeepr/services/widget_service.dart';
import 'package:housekeepr/ui/features/profile/pages/pill_widget_settings_page.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/medication_reminders/medication_form_sheet.dart';
import '../widgets/medication_reminders/medication_list_tab.dart';
import '../widgets/medication_reminders/medication_schedule_tab.dart';

class MedicationRemindersPage extends StatefulWidget {
  final LocalMedicationRepository? repository;

  const MedicationRemindersPage({super.key, this.repository});

  @override
  State<MedicationRemindersPage> createState() =>
      _MedicationRemindersPageState();
}

class _MedicationRemindersPageState extends State<MedicationRemindersPage>
    with SingleTickerProviderStateMixin, WidgetsBindingObserver {
  late final LocalMedicationRepository _repository;
  late final TabController _tabController;

  bool _isLoading = true;
  List<Medication> _medications = [];
  WidgetDoseSummary? _todaySummary;
  DateTime get _selectedDate => DateTime.now();

  @override
  void initState() {
    super.initState();
    _repository = widget.repository ?? LocalMedicationRepository();
    _tabController = TabController(length: 2, vsync: this);
    WidgetsBinding.instance.addObserver(this);
    NotificationService.instance.medicationUpdatesNotifier.addListener(
      _onMedicationNotificationUpdate,
    );
    _loadData();
  }

  @override
  void dispose() {
    NotificationService.instance.medicationUpdatesNotifier.removeListener(
      _onMedicationNotificationUpdate,
    );
    WidgetsBinding.instance.removeObserver(this);
    _tabController.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _reloadFromDiskAndRefresh();
    }
  }

  void _onMedicationNotificationUpdate() {
    if (mounted) {
      _loadData();
    }
  }

  Future<void> _reloadFromDiskAndRefresh() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.reload();
    } catch (_) {}
    if (mounted) {
      await _loadData();
    }
  }

  Future<void> _loadData() async {
    setState(() => _isLoading = true);
    try {
      final meds = await _repository.getMedications();
      final summary = await _repository.getWidgetSummary(_selectedDate);
      if (mounted) {
        setState(() {
          _medications = meds;
          _todaySummary = summary;
          _isLoading = false;
        });
      }
      await _syncWidget();
    } catch (e) {
      if (mounted) {
        setState(() => _isLoading = false);
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Error loading medications: $e')),
        );
      }
    }
  }

  Future<void> _syncWidget() async {
    try {
      final summary = await _repository.getWidgetSummary(DateTime.now());
      await WidgetService.instance.updateMedicationWidget(summary);
    } catch (_) {
      // Ignore widget bridge errors in tests/non-supported environments
    }
  }

  Future<void> _onToggleSlot(TimeOfDaySlot slot, bool currentValue) async {
    final newStatus = currentValue ? DoseStatus.pending : DoseStatus.taken;
    if (newStatus == DoseStatus.taken) {
      AppHaptics.instance.confirm();
    } else {
      AppHaptics.instance.toggleOff();
    }
    await _repository.setSlotDosesStatus(
      date: _selectedDate,
      slot: slot,
      status: newStatus,
    );
    await _loadData();
  }

  Future<void> _onToggleDose(DoseInstance dose) async {
    if (dose.isTaken) {
      AppHaptics.instance.toggleOff();
    } else {
      AppHaptics.instance.confirm();
    }
    await _repository.toggleDoseStatus(dose);
    await _loadData();
  }

  Future<void> _onSetDoseStatus(DoseInstance dose, DoseStatus status) async {
    if (status == DoseStatus.taken) {
      AppHaptics.instance.confirm();
    } else {
      AppHaptics.instance.toggleOff();
    }
    await _repository.recordDoseStatus(
      doseId: dose.id,
      medicationId: dose.medicationId,
      dateKey: Medication.dateToKey(_selectedDate),
      status: status,
    );
    await _loadData();
  }

  Future<void> _openMedicationForm([Medication? existing]) async {
    final result = await showModalBottomSheet<Medication>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (ctx) => MedicationFormSheet(medication: existing),
    );

    if (result != null) {
      await _repository.saveMedication(result);
      if (result.isActive) {
        await NotificationService.instance.scheduleMedicationReminders(result);
      } else {
        await NotificationService.instance.cancelMedicationReminders(result.id);
      }
      await _loadData();
    }
  }

  Future<void> _onToggleMedicationActive(Medication med, bool isActive) async {
    await _repository.setMedicationActive(med.id, isActive);
    final updated = med.copyWith(isActive: isActive);
    if (isActive) {
      await NotificationService.instance.scheduleMedicationReminders(updated);
    } else {
      await NotificationService.instance.cancelMedicationReminders(med.id);
    }
    await _loadData();
  }

  Future<void> _onDeleteMedication(Medication med) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) {
        final l10n = AppLocalizations.of(ctx);
        return AlertDialog(
          title: Text(l10n.deleteMedicationTitle),
          content: Text(l10n.deleteMedicationConfirm(med.name)),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx, false),
              child: Text(l10n.cancel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(ctx, true),
              style: FilledButton.styleFrom(
                backgroundColor: Theme.of(context).colorScheme.error,
              ),
              child: Text(l10n.delete),
            ),
          ],
        );
      },
    );

    if (confirmed == true) {
      await _repository.deleteMedication(med.id);
      await NotificationService.instance.cancelMedicationReminders(med.id);
      await _loadData();
    }
  }

  DoseInstance? _getNextScheduledDose() {
    final summary = _todaySummary;
    if (summary != null) {
      final now = DateTime.now();
      final currentMinutes = now.hour * 60 + now.minute;

      final upcomingToday = summary.allDoses.where((d) {
        final doseMinutes = d.time.hour * 60 + d.time.minute;
        return d.isPending && doseMinutes >= currentMinutes;
      }).toList();

      if (upcomingToday.isNotEmpty) {
        return upcomingToday.first;
      }

      final pendingToday = summary.allDoses.where((d) => d.isPending).toList();
      if (pendingToday.isNotEmpty) {
        return pendingToday.first;
      }
    }

    final activeMeds = _medications
        .where((m) => m.isActive && m.notificationTimes.isNotEmpty)
        .toList();
    if (activeMeds.isNotEmpty) {
      final firstMed = activeMeds.first;
      return DoseInstance(
        id: 'preview',
        medicationId: firstMed.id,
        medicationName: firstMed.name,
        dosage: firstMed.dosage,
        scheduledDate: DateTime.now(),
        time: firstMed.notificationTimes.first,
        slot: firstMed.notificationTimes.first.slot,
      );
    }

    return null;
  }

  void _showWidgetHelp() {
    final nextDose = _getNextScheduledDose();
    final nextMedName = nextDose?.medicationName ?? 'Vitamin D';
    final nextDosage = nextDose?.dosage ?? '1000 IU';

    showModalBottomSheet(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 24, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(
                  Icons.widgets_outlined,
                  color: Theme.of(context).colorScheme.primary,
                  size: 28,
                ),
                const SizedBox(width: 12),
                Text(
                  'Widget & Notifications',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
              ],
            ),
            const SizedBox(height: 16),
            const Text(
              'You can track your daily pills directly from your home screen with a 2x2 widget:\n\n'
              '• ☀️ Daytime slot: Check off morning/afternoon doses\n'
              '• 🌙 Evening slot: Check off evening/night doses\n'
              '• Tap the card header anytime to open this page.',
            ),
            const SizedBox(height: 16),
            ListTile(
              contentPadding: EdgeInsets.zero,
              leading: const Icon(Icons.tune),
              title: Text(AppLocalizations.of(ctx).widgetSettings),
              subtitle: const Text(
                'Hide unused toggles, customize title & dose counts',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.pop(ctx);
                Navigator.of(context).push(
                  MaterialPageRoute(
                    builder: (_) => const PillWidgetSettingsPage(),
                  ),
                );
              },
            ),
            const Divider(),
            const SizedBox(height: 12),
            Row(
              children: [
                Icon(
                  Icons.notifications_active_outlined,
                  color: Theme.of(context).colorScheme.primary,
                  size: 24,
                ),
                const SizedBox(width: 8),
                Text(
                  'Medication Reminder Preview',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(
              'Next scheduled: $nextMedName'
              '${nextDosage.isNotEmpty ? ' ($nextDosage)' : ''}.\n'
              'Includes a "Remind me later" action that reschedules the reminder for 1 hour later.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                color: Theme.of(context).colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 20),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton.icon(
                    icon: const Icon(Icons.refresh),
                    label: Text(AppLocalizations.of(ctx).syncWidget),
                    onPressed: () {
                      Navigator.pop(ctx);
                      _syncWidget();
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(
                          content: Text(
                            AppLocalizations.of(context).widgetRefreshed,
                          ),
                        ),
                      );
                    },
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.icon(
                    icon: const Icon(Icons.notifications_active),
                    label: Text(
                      AppLocalizations.of(ctx).testNotificationAction,
                    ),
                    onPressed: () async {
                      Navigator.pop(ctx);
                      await NotificationService.instance
                          .showTestMedicationNotification(
                            medicationName: nextMedName,
                            dosage: nextDosage,
                            medicationId: nextDose?.medicationId,
                            doseId: nextDose?.id,
                            dateKey: nextDose == null
                                ? null
                                : Medication.dateToKey(nextDose.scheduledDate),
                          );
                      if (mounted) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text(
                              'Test notification sent for $nextMedName'
                              '${nextDosage.isNotEmpty ? ' ($nextDosage)' : ''}',
                            ),
                          ),
                        );
                      }
                    },
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return Scaffold(
      appBar: AppBar(
        title: Text(l10n.medicationReminders),
        actions: [
          IconButton(
            icon: const Icon(Icons.widgets_outlined),
            tooltip: 'Home-Screen Widget',
            onPressed: _showWidgetHelp,
          ),
        ],
        bottom: TabBar(
          controller: _tabController,
          tabs: [
            Tab(text: l10n.todaysSchedule, icon: const Icon(Icons.today)),
            Tab(text: l10n.medicationsTab, icon: const Icon(Icons.medication)),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openMedicationForm(),
        icon: const Icon(Icons.add),
        label: Text(l10n.addMedication),
      ),
      body: _isLoading
          ? const Center(child: CircularProgressIndicator())
          : TabBarView(
              controller: _tabController,
              children: [
                MedicationScheduleTab(
                  todaySummary: _todaySummary,
                  hasMedications: _medications.isNotEmpty,
                  onToggleSlot: _onToggleSlot,
                  onToggleDose: _onToggleDose,
                  onSetDoseStatus: _onSetDoseStatus,
                ),
                MedicationListTab(
                  medications: _medications,
                  onTapMedication: _openMedicationForm,
                  onToggleActive: _onToggleMedicationActive,
                  onDeleteMedication: _onDeleteMedication,
                ),
              ],
            ),
    );
  }
}
