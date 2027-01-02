import 'package:flutter/material.dart';

import '../../contracts/health_record_metadata.dart';
import '../models/challenge_goal_def.dart';

/// Modal bottom sheet for adding a new versioned daily goal to a challenge run.
///
/// The newly created goal uses `effectiveFrom = effectiveDateKey` so earlier
/// daily logs are never mutated.
class AddGoalSheet extends StatefulWidget {
  const AddGoalSheet({
    super.key,
    required this.runId,
    required this.effectiveDateKey,
    this.nextSortOrder = 0,
  });

  final String runId;
  final String effectiveDateKey;
  final int nextSortOrder;

  static Future<ChallengeGoalDef?> show(
    BuildContext context, {
    required String runId,
    required String effectiveDateKey,
    int nextSortOrder = 0,
  }) {
    return showModalBottomSheet<ChallengeGoalDef>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => AddGoalSheet(
        runId: runId,
        effectiveDateKey: effectiveDateKey,
        nextSortOrder: nextSortOrder,
      ),
    );
  }

  @override
  State<AddGoalSheet> createState() => _AddGoalSheetState();
}

class _AddGoalSheetState extends State<AddGoalSheet> {
  final _formKey = GlobalKey<FormState>();
  final _labelController = TextEditingController();
  final _categoryController = TextEditingController(text: 'Custom');
  final _targetController = TextEditingController();
  final _unitController = TextEditingController();

  ChallengeGoalType _type = ChallengeGoalType.boolean;
  ChallengeGoalCadence _cadence = ChallengeGoalCadence.daily;
  ChallengeAutofillSource _autofillSource = ChallengeAutofillSource.none;
  bool _isUpperBound = false;
  List<String> _reminderTimes = <String>[];

  @override
  void dispose() {
    _labelController.dispose();
    _categoryController.dispose();
    _targetController.dispose();
    _unitController.dispose();
    super.dispose();
  }

  void _submit() {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final target = _type == ChallengeGoalType.numeric
        ? double.tryParse(_targetController.text.trim())
        : null;
    final unit =
        _type == ChallengeGoalType.numeric &&
            _unitController.text.trim().isNotEmpty
        ? _unitController.text.trim()
        : null;
    final goal = ChallengeGoalDef(
      id: HealthRecordMetadata.generateId(),
      runId: widget.runId,
      label: _labelController.text.trim(),
      category: _categoryController.text.trim().isEmpty
          ? 'Custom'
          : _categoryController.text.trim(),
      type: _type,
      targetValue: target,
      isUpperBound: _type == ChallengeGoalType.numeric ? _isUpperBound : false,
      unit: unit,
      cadence: _cadence,
      autofillSource: _autofillSource,
      reminderTimes: _reminderTimes,
      effectiveFrom: widget.effectiveDateKey,
      sortOrder: widget.nextSortOrder,
      updatedAt: HealthRecordMetadata.nowUtcIso(),
    );
    Navigator.of(context).pop(goal);
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final theme = Theme.of(context);

    return SafeArea(
      top: false,
      child: SingleChildScrollView(
        padding: EdgeInsets.fromLTRB(20, 0, 20, 20 + bottomInset),
        child: Form(
          key: _formKey,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Add Daily Goal',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Applies starting ${widget.effectiveDateKey}. Past days stay unchanged.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 16),
              TextFormField(
                controller: _labelController,
                decoration: const InputDecoration(
                  labelText: 'Goal label',
                  hintText: 'e.g., Stretch 10 min',
                  border: OutlineInputBorder(),
                ),
                textCapitalization: TextCapitalization.sentences,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Enter a goal label';
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _categoryController,
                decoration: const InputDecoration(
                  labelText: 'Category',
                  border: OutlineInputBorder(),
                ),
                textCapitalization: TextCapitalization.words,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<ChallengeGoalType>(
                initialValue: _type,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Rule type',
                  border: OutlineInputBorder(),
                ),
                items: const <DropdownMenuItem<ChallengeGoalType>>[
                  DropdownMenuItem(
                    value: ChallengeGoalType.boolean,
                    child: Text('Checkmark (yes / no)'),
                  ),
                  DropdownMenuItem(
                    value: ChallengeGoalType.numeric,
                    child: Text('Numeric target (e.g., ml, pages, kcal)'),
                  ),
                  DropdownMenuItem(
                    value: ChallengeGoalType.note,
                    child: Text('1-line text note'),
                  ),
                ],
                onChanged: (value) {
                  if (value == null) return;
                  setState(() {
                    _type = value;
                    if (_type == ChallengeGoalType.note) {
                      _autofillSource = ChallengeAutofillSource.none;
                    }
                  });
                },
              ),
              if (_type == ChallengeGoalType.numeric) ...<Widget>[
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      flex: 2,
                      child: TextFormField(
                        controller: _targetController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Target',
                          hintText: 'e.g., 3000',
                          border: OutlineInputBorder(),
                        ),
                        validator: (value) {
                          if (_type != ChallengeGoalType.numeric) return null;
                          final parsed = double.tryParse(value?.trim() ?? '');
                          if (parsed == null || parsed <= 0) {
                            return 'Enter > 0';
                          }
                          return null;
                        },
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: TextFormField(
                        controller: _unitController,
                        decoration: const InputDecoration(
                          labelText: 'Unit',
                          hintText: 'ml / pages',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Upper-bound target (stay at or below)'),
                  subtitle: const Text(
                    'Useful for calorie limits like 1,800 kcal',
                  ),
                  value: _isUpperBound,
                  onChanged: (val) => setState(() => _isUpperBound = val),
                ),
              ],
              const SizedBox(height: 12),
              DropdownButtonFormField<ChallengeGoalCadence>(
                initialValue: _cadence,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Cadence',
                  border: OutlineInputBorder(),
                ),
                items: const <DropdownMenuItem<ChallengeGoalCadence>>[
                  DropdownMenuItem(
                    value: ChallengeGoalCadence.daily,
                    child: Text('Every day'),
                  ),
                  DropdownMenuItem(
                    value: ChallengeGoalCadence.gymDay,
                    child: Text('Gym Days only'),
                  ),
                  DropdownMenuItem(
                    value: ChallengeGoalCadence.restDay,
                    child: Text('Active Rest Days only'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) setState(() => _cadence = value);
                },
              ),
              if (_type != ChallengeGoalType.note) ...<Widget>[
                const SizedBox(height: 12),
                DropdownButtonFormField<ChallengeAutofillSource>(
                  initialValue: _autofillSource,
                  isExpanded: true,
                  decoration: const InputDecoration(
                    labelText: 'Auto-fill from',
                    border: OutlineInputBorder(),
                  ),
                  items: const <DropdownMenuItem<ChallengeAutofillSource>>[
                    DropdownMenuItem(
                      value: ChallengeAutofillSource.none,
                      child: Text('None (manual entry)'),
                    ),
                    DropdownMenuItem(
                      value: ChallengeAutofillSource.foodCalories,
                      child: Text('Food Trackr — Daily calories'),
                    ),
                    DropdownMenuItem(
                      value: ChallengeAutofillSource.foodHydration,
                      child: Text('Food Trackr — Daily water (ml)'),
                    ),
                    DropdownMenuItem(
                      value: ChallengeAutofillSource.openGymWorkout,
                      child: Text('OpenGym — Workout logged today'),
                    ),
                  ],
                  onChanged: (value) {
                    if (value != null) {
                      setState(() => _autofillSource = value);
                    }
                  },
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Reminder times (optional)',
                      style: theme.textTheme.labelLarge,
                    ),
                  ),
                  TextButton.icon(
                    onPressed: () async {
                      final picked = await showTimePicker(
                        context: context,
                        initialTime: const TimeOfDay(hour: 9, minute: 0),
                      );
                      if (picked == null) return;
                      final key =
                          '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                      setState(() {
                        _reminderTimes = normalizeChallengeReminderTimes(
                          <String>[..._reminderTimes, key],
                        );
                      });
                    },
                    icon: const Icon(Icons.alarm_add, size: 18),
                    label: const Text('Add time'),
                  ),
                ],
              ),
              if (_reminderTimes.isNotEmpty)
                Wrap(
                  spacing: 8,
                  runSpacing: 4,
                  children: _reminderTimes
                      .map(
                        (time) => InputChip(
                          avatar: const Icon(
                            Icons.notifications_none,
                            size: 16,
                          ),
                          label: Text(time),
                          onDeleted: () => setState(() {
                            _reminderTimes = _reminderTimes
                                .where((t) => t != time)
                                .toList();
                          }),
                        ),
                      )
                      .toList(),
                ),
              const SizedBox(height: 20),
              FilledButton.icon(
                onPressed: _submit,
                icon: const Icon(Icons.add),
                label: const Text('Add Goal'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
