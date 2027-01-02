import 'package:flutter/material.dart';

import '../../contracts/health_record_metadata.dart';
import '../models/challenge_goal_block.dart';
import '../models/challenge_goal_def.dart';

/// Result returned from [ChallengeBlockEditorSheet].
class ChallengeBlockEditorResult {
  const ChallengeBlockEditorResult({
    required this.block,
    required this.saveToLibrary,
  });

  final ChallengeGoalBlock block;
  final bool saveToLibrary;
}

/// Modal bottom sheet for creating or editing a reusable [ChallengeGoalBlock].
class ChallengeBlockEditorSheet extends StatefulWidget {
  const ChallengeBlockEditorSheet({
    super.key,
    this.initialBlock,
    this.showSaveToLibraryToggle = true,
    this.defaultSaveToLibrary = true,
  });

  final ChallengeGoalBlock? initialBlock;
  final bool showSaveToLibraryToggle;
  final bool defaultSaveToLibrary;

  static Future<ChallengeBlockEditorResult?> show(
    BuildContext context, {
    ChallengeGoalBlock? initialBlock,
    bool showSaveToLibraryToggle = true,
    bool defaultSaveToLibrary = true,
  }) {
    return showModalBottomSheet<ChallengeBlockEditorResult>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => ChallengeBlockEditorSheet(
        initialBlock: initialBlock,
        showSaveToLibraryToggle: showSaveToLibraryToggle,
        defaultSaveToLibrary: defaultSaveToLibrary,
      ),
    );
  }

  @override
  State<ChallengeBlockEditorSheet> createState() =>
      _ChallengeBlockEditorSheetState();
}

class _ChallengeBlockEditorSheetState extends State<ChallengeBlockEditorSheet> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _labelController;
  late final TextEditingController _categoryController;
  late final TextEditingController _targetController;
  late final TextEditingController _unitController;

  late ChallengeGoalType _type;
  late ChallengeGoalCadence _cadence;
  late ChallengeAutofillSource _autofillSource;
  late bool _isUpperBound;
  late List<String> _reminderTimes;
  late bool _saveToLibrary;

  @override
  void initState() {
    super.initState();
    final b = widget.initialBlock;
    _labelController = TextEditingController(text: b?.label ?? '');
    _categoryController = TextEditingController(text: b?.category ?? 'Custom');
    _targetController = TextEditingController(
      text: b?.targetValue != null
          ? (b!.targetValue == b.targetValue!.roundToDouble()
                ? b.targetValue!.round().toString()
                : b.targetValue!.toStringAsFixed(1))
          : '',
    );
    _unitController = TextEditingController(text: b?.unit ?? '');
    _type = b?.type ?? ChallengeGoalType.boolean;
    _cadence = b?.cadence ?? ChallengeGoalCadence.daily;
    _autofillSource = b?.autofillSource ?? ChallengeAutofillSource.none;
    _isUpperBound = b?.isUpperBound ?? false;
    _reminderTimes = List<String>.from(b?.reminderTimes ?? const <String>[]);
    _saveToLibrary = widget.defaultSaveToLibrary;
  }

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
    final existing = widget.initialBlock;
    final block = ChallengeGoalBlock(
      id: (existing != null && !existing.isBuiltIn)
          ? existing.id
          : HealthRecordMetadata.generateId(),
      label: _labelController.text.trim(),
      category: _categoryController.text.trim().isEmpty
          ? 'Custom'
          : _categoryController.text.trim(),
      type: _type,
      targetValue: target,
      isUpperBound: _type == ChallengeGoalType.numeric ? _isUpperBound : false,
      unit: unit,
      cadence: _cadence,
      autofillSource: _type == ChallengeGoalType.note
          ? ChallengeAutofillSource.none
          : _autofillSource,
      reminderTimes: _reminderTimes,
      isBuiltIn: false,
      updatedAt: HealthRecordMetadata.nowUtcIso(),
    );
    Navigator.of(context).pop(
      ChallengeBlockEditorResult(
        block: block,
        saveToLibrary: widget.showSaveToLibraryToggle && _saveToLibrary,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    final theme = Theme.of(context);
    final isEditing = widget.initialBlock != null;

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
                isEditing ? 'Edit Block' : 'Create Custom Block',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _labelController,
                decoration: const InputDecoration(
                  labelText: 'Block label',
                  hintText: 'e.g., Cold shower 2 min',
                  border: OutlineInputBorder(),
                ),
                textCapitalization: TextCapitalization.sentences,
                validator: (value) {
                  if (value == null || value.trim().isEmpty) {
                    return 'Enter a label';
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
                  title: const Text('Upper-bound target (≤ target)'),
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
                    if (value != null) setState(() => _autofillSource = value);
                  },
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Default reminder times',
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
                          avatar: const Icon(Icons.alarm, size: 16),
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
              if (widget.showSaveToLibraryToggle)
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: const Text('Save to Custom Blocks library'),
                  subtitle: const Text('Reuse this block across challenges'),
                  value: _saveToLibrary,
                  onChanged: (val) => setState(() => _saveToLibrary = val),
                ),
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _submit,
                icon: Icon(isEditing ? Icons.check : Icons.add),
                label: Text(isEditing ? 'Save Block' : 'Add Block'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
