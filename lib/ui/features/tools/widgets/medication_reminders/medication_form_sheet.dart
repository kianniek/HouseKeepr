import 'package:flutter/material.dart';
import 'package:housekeepr/generated/app_localizations.dart';
import 'package:housekeepr/models/medication.dart';
import 'package:housekeepr/services/notification_service.dart';
import 'package:housekeepr/ui/common/app_theme.dart';
import 'package:housekeepr/ui/common/design_tokens.dart';
import 'package:housekeepr/ui/common/widgets/keyboard_inset_padding.dart';

class MedicationFormSheet extends StatefulWidget {
  final Medication? medication;

  const MedicationFormSheet({super.key, this.medication});

  @override
  State<MedicationFormSheet> createState() => _MedicationFormSheetState();
}

class _MedicationFormSheetState extends State<MedicationFormSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  late final TextEditingController _dosageController;
  late MedicationRecurrenceType _recurrenceType;
  late List<int> _daysOfWeek;
  late int _intervalDays;
  late DateTime _startDate;
  DateTime? _endDate;
  late List<MedicationTime> _notificationTimes;

  @override
  void initState() {
    super.initState();
    final m = widget.medication;
    _nameController = TextEditingController(text: m?.name ?? '');
    _dosageController = TextEditingController(text: m?.dosage ?? '');
    _recurrenceType = m?.recurrenceType ?? MedicationRecurrenceType.daily;
    _daysOfWeek = List<int>.from(m?.daysOfWeek ?? [1, 2, 3, 4, 5, 6, 7]);
    _intervalDays = m?.intervalDays ?? 1;
    _startDate = m?.startDate ?? DateTime.now();
    _endDate = m?.endDate;
    _notificationTimes = List<MedicationTime>.from(
      m?.notificationTimes ?? [MedicationTime(hour: 8, minute: 0)],
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _dosageController.dispose();
    super.dispose();
  }

  Future<void> _addNotificationTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: const TimeOfDay(hour: 8, minute: 0),
    );
    if (picked != null) {
      final newTime = MedicationTime(hour: picked.hour, minute: picked.minute);
      if (!_notificationTimes.any(
        (t) => t.hour == newTime.hour && t.minute == newTime.minute,
      )) {
        setState(() {
          _notificationTimes.add(newTime);
          _notificationTimes.sort((a, b) {
            final h = a.hour.compareTo(b.hour);
            return h != 0 ? h : a.minute.compareTo(b.minute);
          });
        });
      }
    }
  }

  void _onSave() {
    if (!_formKey.currentState!.validate()) return;
    if (_notificationTimes.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(AppLocalizations.of(context).addNotificationTimeError),
        ),
      );
      return;
    }

    final id =
        widget.medication?.id ?? 'med_${DateTime.now().millisecondsSinceEpoch}';
    final med = Medication(
      id: id,
      name: _nameController.text.trim(),
      dosage: _dosageController.text.trim(),
      isActive: widget.medication?.isActive ?? true,
      recurrenceType: _recurrenceType,
      daysOfWeek: _daysOfWeek,
      intervalDays: _intervalDays,
      startDate: _startDate,
      endDate: _endDate,
      notificationTimes: _notificationTimes,
      createdAt: widget.medication?.createdAt,
    );

    Navigator.pop(context, med);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final l10n = AppLocalizations.of(context);
    final isEditing = widget.medication != null;

    return KeyboardInsetPadding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
      child: Form(
        key: _formKey,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              Center(
                child: Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.outlineVariant,
                    borderRadius: BorderRadius.circular(2),
                  ),
                ),
              ),
              const SizedBox(height: 16),
              Text(
                isEditing ? l10n.editMedication : l10n.addMedication,
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _nameController,
                decoration: InputDecoration(
                  labelText: l10n.medicationNameLabel,
                  hintText: l10n.medicationNameHint,
                  prefixIcon: const Icon(Icons.medication),
                  border: const OutlineInputBorder(),
                ),
                validator: (val) => val == null || val.trim().isEmpty
                    ? l10n.medicationNameRequired
                    : null,
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _dosageController,
                decoration: InputDecoration(
                  labelText: l10n.dosageOptionalLabel,
                  hintText: l10n.dosageHint,
                  prefixIcon: const Icon(Icons.fitness_center),
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 20),
              Text(
                l10n.scheduleAndRecurrence,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              SegmentedButton<MedicationRecurrenceType>(
                segments: [
                  ButtonSegment(
                    value: MedicationRecurrenceType.daily,
                    label: Text(l10n.recurrenceDaily),
                  ),
                  ButtonSegment(
                    value: MedicationRecurrenceType.specificDaysOfWeek,
                    label: Text(l10n.recurrenceDaysOfWeek),
                  ),
                  ButtonSegment(
                    value: MedicationRecurrenceType.intervalDays,
                    label: Text(l10n.recurrenceInterval),
                  ),
                ],
                selected: {_recurrenceType},
                onSelectionChanged: (set) {
                  setState(() => _recurrenceType = set.first);
                },
              ),
              const SizedBox(height: 12),
              if (_recurrenceType ==
                  MedicationRecurrenceType.specificDaysOfWeek) ...[
                Wrap(
                  spacing: 6,
                  children: List.generate(7, (i) {
                    final day = i + 1;
                    const labels = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
                    final isSelected = _daysOfWeek.contains(day);
                    return FilterChip(
                      label: Text(labels[i]),
                      selected: isSelected,
                      onSelected: (selected) {
                        setState(() {
                          if (selected) {
                            _daysOfWeek.add(day);
                            _daysOfWeek.sort();
                          } else if (_daysOfWeek.length > 1) {
                            _daysOfWeek.remove(day);
                          }
                        });
                      },
                    );
                  }),
                ),
                const SizedBox(height: 12),
              ],
              if (_recurrenceType == MedicationRecurrenceType.intervalDays) ...[
                Row(
                  children: [
                    const Text('Every '),
                    SizedBox(
                      width: 60,
                      child: TextFormField(
                        initialValue: _intervalDays.toString(),
                        keyboardType: TextInputType.number,
                        textAlign: TextAlign.center,
                        decoration: const InputDecoration(
                          isDense: true,
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (val) {
                          final parsed = int.tryParse(val);
                          if (parsed != null && parsed > 0) {
                            _intervalDays = parsed;
                          }
                        },
                      ),
                    ),
                    const Text(' days'),
                  ],
                ),
                const SizedBox(height: 12),
              ],
              const SizedBox(height: 12),
              Text(
                l10n.notificationTimes,
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.bold,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ..._notificationTimes.map((time) {
                    final isMorning = time.slot == TimeOfDaySlot.morning;
                    final semantic = AppSemanticColors.of(context);
                    return Chip(
                      avatar: Icon(
                        isMorning
                            ? Icons.wb_sunny_rounded
                            : Icons.nightlight_round,
                        size: AppSizing.iconXs,
                        color: isMorning
                            ? semantic.daytimeAccent
                            : semantic.eveningAccent,
                      ),
                      label: Text(time.format24h()),
                      onDeleted: _notificationTimes.length > 1
                          ? () {
                              setState(() {
                                _notificationTimes.remove(time);
                              });
                            }
                          : null,
                    );
                  }),
                  ActionChip(
                    avatar: const Icon(Icons.add, size: 16),
                    label: Text(l10n.addTime),
                    onPressed: _addNotificationTime,
                  ),
                ],
              ),
              const SizedBox(height: 24),
              Row(
                children: [
                  TextButton.icon(
                    icon: const Icon(
                      Icons.notifications_active_outlined,
                      size: 18,
                    ),
                    label: Text(l10n.testButton),
                    onPressed: () {
                      final name = _nameController.text.trim();
                      final dosage = _dosageController.text.trim();
                      NotificationService.instance
                          .showTestMedicationNotification(
                            medicationName: name.isNotEmpty
                                ? name
                                : 'Vitamin D',
                            dosage: dosage.isNotEmpty ? dosage : '1000 IU',
                          );
                      ScaffoldMessenger.of(context).showSnackBar(
                        SnackBar(content: Text(l10n.testNotificationSent)),
                      );
                    },
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: Text(l10n.cancel),
                  ),
                  const SizedBox(width: 12),
                  FilledButton(
                    onPressed: _onSave,
                    child: Text(
                      isEditing ? l10n.saveChanges : l10n.addMedication,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
