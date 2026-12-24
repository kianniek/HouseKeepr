import 'package:flutter/material.dart';

import '../../models/server_connection.dart';
import '../../state/open_gym_controller.dart';

/// Equipment settings with all 6 modals: Plates, Dumbbells, Your bars,
/// Resistance bands, Bench, and New equipment profile.
class EquipmentSettingsPage extends StatelessWidget {
  const EquipmentSettingsPage({super.key, required this.controller});

  final OpenGymController controller;

  static const List<double> _standardPlatesKg = <double>[
    25,
    20,
    15,
    10,
    5,
    2.5,
    1.25,
    0.5,
  ];

  static const List<double> _standardDumbbellsKg = <double>[
    2.5,
    5,
    7.5,
    10,
    12.5,
    15,
    17.5,
    20,
    22.5,
    25,
    27.5,
    30,
    32.5,
    35,
    40,
    45,
    50,
  ];

  static const List<String> _standardBands = <String>[
    'Extra Light (Yellow)',
    'Light (Red)',
    'Medium (Black)',
    'Heavy (Purple)',
    'Extra Heavy (Green)',
    'Monster (Blue)',
  ];

  Future<void> _showPlatesModal(
    BuildContext context,
    OpenGymPreferences prefs,
  ) async {
    final selected = Set<double>.from(prefs.ownedPlates);
    final customCtrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final allOptions = <double>{..._standardPlatesKg, ...selected}
            ..removeWhere((e) => e <= 0);
          final sorted = allOptions.toList()..sort((a, b) => b.compareTo(a));
          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              16 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text('Plates (${prefs.weightUnit})',
                    style: Theme.of(ctx).textTheme.titleLarge),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: sorted.map((w) {
                    final isOn = selected.contains(w);
                    return FilterChip(
                      label: Text('$w ${prefs.weightUnit}'),
                      selected: isOn,
                      onSelected: (v) => setModalState(() {
                        if (v) {
                          selected.add(w);
                        } else {
                          selected.remove(w);
                        }
                      }),
                    );
                  }).toList(),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: customCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Add custom plate (${prefs.weightUnit})',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: () {
                        final v = double.tryParse(customCtrl.text.trim());
                        if (v != null && v > 0) {
                          setModalState(() => selected.add(v));
                          customCtrl.clear();
                        }
                      },
                      child: const Text('Add'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: () async {
                      final list = selected.toList()
                        ..sort((a, b) => b.compareTo(a));
                      await controller.savePreferences(
                        prefs.copyWith(ownedPlates: list),
                      );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                    child: const Text('Save'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showDumbbellsModal(
    BuildContext context,
    OpenGymPreferences prefs,
  ) async {
    final selected = Set<double>.from(prefs.ownedDumbbells);
    final customCtrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final allOptions = <double>{..._standardDumbbellsKg, ...selected}
            ..removeWhere((e) => e <= 0);
          final sorted = allOptions.toList()..sort();
          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              16 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text(
                      'Dumbbells (${prefs.weightUnit})',
                      style: Theme.of(ctx).textTheme.titleLarge,
                    ),
                    const Spacer(),
                    TextButton(
                      onPressed: () => setModalState(
                        () => selected.addAll(_standardDumbbellsKg),
                      ),
                      child: const Text('Select all'),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 240),
                  child: SingleChildScrollView(
                    child: Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: sorted.map((w) {
                        return FilterChip(
                          label: Text('$w'),
                          selected: selected.contains(w),
                          onSelected: (v) => setModalState(() {
                            if (v) {
                              selected.add(w);
                            } else {
                              selected.remove(w);
                            }
                          }),
                        );
                      }).toList(),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: customCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Add dumbbell (${prefs.weightUnit})',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: () {
                        final v = double.tryParse(customCtrl.text.trim());
                        if (v != null && v > 0) {
                          setModalState(() => selected.add(v));
                          customCtrl.clear();
                        }
                      },
                      child: const Text('Add'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: () async {
                      final list = selected.toList()..sort();
                      await controller.savePreferences(
                        prefs.copyWith(ownedDumbbells: list),
                      );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                    child: const Text('Save'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showBarsModal(
    BuildContext context,
    OpenGymPreferences prefs,
  ) async {
    final bars = List<double>.from(prefs.barWeights);
    var defaultBar = prefs.barWeightKg;
    final customCtrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            16,
            16,
            16 + MediaQuery.of(ctx).viewInsets.bottom,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Your bars (${prefs.weightUnit})',
                style: Theme.of(ctx).textTheme.titleLarge,
              ),
              const SizedBox(height: 4),
              const Text('Tap a bar to set it as your default barbell.'),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: bars.map((w) {
                  final isDefault = (w - defaultBar).abs() < 0.01;
                  return InputChip(
                    label: Text(
                      '$w ${prefs.weightUnit}${isDefault ? ' (Default)' : ''}',
                    ),
                    selected: isDefault,
                    onSelected: (_) => setModalState(() => defaultBar = w),
                    onDeleted: bars.length > 1
                        ? () => setModalState(() {
                              bars.remove(w);
                              if (isDefault && bars.isNotEmpty) {
                                defaultBar = bars.first;
                              }
                            })
                        : null,
                  );
                }).toList(),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: customCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Add bar weight (${prefs.weightUnit})',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: () {
                      final v = double.tryParse(customCtrl.text.trim());
                      if (v != null && v > 0 && !bars.contains(v)) {
                        setModalState(() => bars.add(v));
                        customCtrl.clear();
                      }
                    },
                    child: const Text('Add'),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Align(
                alignment: Alignment.centerRight,
                child: FilledButton(
                  onPressed: () async {
                    bars.sort((a, b) => b.compareTo(a));
                    await controller.savePreferences(
                      prefs.copyWith(
                        barWeights: bars,
                        barWeightKg: defaultBar,
                      ),
                    );
                    if (ctx.mounted) Navigator.of(ctx).pop();
                  },
                  child: const Text('Save'),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _showBandsModal(
    BuildContext context,
    OpenGymPreferences prefs,
  ) async {
    final selected = Set<String>.from(prefs.resistanceBands);
    final customCtrl = TextEditingController();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) {
          final all = <String>{..._standardBands, ...selected}.toList();
          return Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              16,
              16,
              16 + MediaQuery.of(ctx).viewInsets.bottom,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Resistance bands',
                  style: Theme.of(ctx).textTheme.titleLarge,
                ),
                const SizedBox(height: 8),
                ...all.map(
                  (band) => CheckboxListTile(
                    dense: true,
                    title: Text(band),
                    value: selected.contains(band),
                    onChanged: (v) => setModalState(() {
                      if (v == true) {
                        selected.add(band);
                      } else {
                        selected.remove(band);
                      }
                    }),
                  ),
                ),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: customCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Add custom band',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonal(
                      onPressed: () {
                        final text = customCtrl.text.trim();
                        if (text.isNotEmpty) {
                          setModalState(() => selected.add(text));
                          customCtrl.clear();
                        }
                      },
                      child: const Text('Add'),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Align(
                  alignment: Alignment.centerRight,
                  child: FilledButton(
                    onPressed: () async {
                      await controller.savePreferences(
                        prefs.copyWith(resistanceBands: selected.toList()),
                      );
                      if (ctx.mounted) Navigator.of(ctx).pop();
                    },
                    child: const Text('Save'),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showBenchModal(
    BuildContext context,
    OpenGymPreferences prefs,
  ) async {
    var bench = prefs.benchType;
    await showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Bench'),
          content: RadioGroup<String>(
            groupValue: bench,
            onChanged: (v) {
              if (v != null) setDialogState(() => bench = v);
            },
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: const <({String id, String label})>[
                (id: 'adjustable', label: 'Adjustable bench (Flat / Incline)'),
                (id: 'flat', label: 'Flat bench only'),
                (id: 'none', label: 'No bench'),
              ].map((opt) {
                return RadioListTile<String>(
                  title: Text(opt.label),
                  value: opt.id,
                );
              }).toList(),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                await controller.savePreferences(
                  prefs.copyWith(benchType: bench),
                );
                if (ctx.mounted) Navigator.of(ctx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _showNewProfileModal(
    BuildContext context,
    OpenGymPreferences prefs,
  ) async {
    final nameCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('New equipment profile'),
        content: TextField(
          controller: nameCtrl,
          autofocus: true,
          decoration: const InputDecoration(
            labelText: 'Profile name (e.g. Home Gym, Commercial)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final name = nameCtrl.text.trim();
              if (name.isEmpty) return;
              final profile = <String, dynamic>{
                'id': 'eq_${DateTime.now().millisecondsSinceEpoch}',
                'name': name,
                'ownedPlates': prefs.ownedPlates,
                'ownedDumbbells': prefs.ownedDumbbells,
                'barWeights': prefs.barWeights,
                'barWeightKg': prefs.barWeightKg,
                'resistanceBands': prefs.resistanceBands,
                'benchType': prefs.benchType,
              };
              final next = <Map<String, dynamic>>[
                ...prefs.equipmentProfiles,
                profile,
              ];
              await controller.savePreferences(
                prefs.copyWith(equipmentProfiles: next),
              );
              if (ctx.mounted) Navigator.of(ctx).pop();
            },
            child: const Text('Save Profile'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final prefs = controller.preferences;
        final unit = prefs.weightUnit;
        return Scaffold(
          appBar: AppBar(title: const Text('Equipment')),
          body: ListView(
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.album_outlined),
                title: const Text('Plates'),
                subtitle: Text(
                  prefs.ownedPlates.isEmpty
                      ? 'None selected'
                      : '${prefs.ownedPlates.join(', ')} $unit',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showPlatesModal(context, prefs),
              ),
              ListTile(
                leading: const Icon(Icons.fitness_center_outlined),
                title: const Text('Dumbbells'),
                subtitle: Text(
                  prefs.ownedDumbbells.isEmpty
                      ? 'Not configured'
                      : '${prefs.ownedDumbbells.length} sizes (${prefs.ownedDumbbells.first}–${prefs.ownedDumbbells.last} $unit)',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showDumbbellsModal(context, prefs),
              ),
              ListTile(
                leading: const Icon(Icons.horizontal_rule_rounded),
                title: const Text('Your bars'),
                subtitle: Text(
                  'Default: ${prefs.barWeightKg} $unit • ${prefs.barWeights.length} bar(s)',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showBarsModal(context, prefs),
              ),
              ListTile(
                leading: const Icon(Icons.waves_outlined),
                title: const Text('Resistance bands'),
                subtitle: Text(
                  prefs.resistanceBands.isEmpty
                      ? 'None selected'
                      : prefs.resistanceBands.join(', '),
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showBandsModal(context, prefs),
              ),
              ListTile(
                leading: const Icon(Icons.chair_alt_outlined),
                title: const Text('Bench'),
                subtitle: Text(
                  prefs.benchType == 'flat'
                      ? 'Flat bench only'
                      : prefs.benchType == 'none'
                      ? 'No bench'
                      : 'Adjustable bench',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showBenchModal(context, prefs),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.add_circle_outline),
                title: const Text('New equipment profile'),
                subtitle: const Text(
                  'Save current plates, bars, dumbbells & bench as a preset',
                ),
                onTap: () => _showNewProfileModal(context, prefs),
              ),
              if (prefs.equipmentProfiles.isNotEmpty) ...<Widget>[
                const Divider(),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                  child: Text(
                    'Saved profiles',
                    style: Theme.of(context).textTheme.labelLarge?.copyWith(
                      color: Theme.of(context).colorScheme.primary,
                    ),
                  ),
                ),
                for (var i = 0; i < prefs.equipmentProfiles.length; i++)
                  Builder(
                    builder: (ctx) {
                      final p = prefs.equipmentProfiles[i];
                      final name = (p['name'] as String?) ?? 'Profile ${i + 1}';
                      return ListTile(
                        title: Text(name),
                        subtitle: Text('Bench: ${p['benchType'] ?? 'adjustable'}'),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            TextButton(
                              onPressed: () async {
                                await controller.savePreferences(
                                  prefs.copyWith(
                                    ownedPlates: (p['ownedPlates'] as List?)
                                            ?.whereType<num>()
                                            .map((e) => e.toDouble())
                                            .toList() ??
                                        prefs.ownedPlates,
                                    ownedDumbbells:
                                        (p['ownedDumbbells'] as List?)
                                                ?.whereType<num>()
                                                .map((e) => e.toDouble())
                                                .toList() ??
                                            prefs.ownedDumbbells,
                                    barWeights: (p['barWeights'] as List?)
                                            ?.whereType<num>()
                                            .map((e) => e.toDouble())
                                            .toList() ??
                                        prefs.barWeights,
                                    barWeightKg:
                                        (p['barWeightKg'] as num?)?.toDouble() ??
                                            prefs.barWeightKg,
                                    resistanceBands:
                                        (p['resistanceBands'] as List?)
                                                ?.whereType<String>()
                                                .toList() ??
                                            prefs.resistanceBands,
                                    benchType: (p['benchType'] as String?) ??
                                        prefs.benchType,
                                  ),
                                );
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text('Applied "$name".'),
                                    ),
                                  );
                                }
                              },
                              child: const Text('Apply'),
                            ),
                            IconButton(
                              icon: const Icon(Icons.delete_outline),
                              onPressed: () {
                                final next = List<Map<String, dynamic>>.from(
                                  prefs.equipmentProfiles,
                                )..removeAt(i);
                                controller.savePreferences(
                                  prefs.copyWith(equipmentProfiles: next),
                                );
                              },
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}
