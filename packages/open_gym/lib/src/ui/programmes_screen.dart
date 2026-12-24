import 'package:flutter/material.dart';

import '../data/exercise_catalog.dart';
import '../models/programme.dart';
import '../state/open_gym_controller.dart';
import 'widgets/undo_toast.dart';

/// Weekly training programmes screen mapping weekdays (Mon–Sun) to routines
/// and supporting multi-week periodization blocks (%1RM, RPE, deloads).
class ProgrammesScreen extends StatelessWidget {
  const ProgrammesScreen({super.key, required this.controller});

  final OpenGymController controller;

  static const List<String> _weekdayNames = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const List<
    ({
      String id,
      String name,
      String description,
      int weekCount,
      List<({bool isDeload, double? rpe, double? pct1Rm})> weeks,
    })
  >
  _starterProgrammes =
      <
        ({
          String id,
          String name,
          String description,
          int weekCount,
          List<({bool isDeload, double? rpe, double? pct1Rm})> weeks,
        })
      >[
        (
          id: 'strength_4w',
          name: 'Strength block 4w',
          description:
              '4-week %1RM progression ramping 75% → 80% → 85% with a week 4 deload.',
          weekCount: 4,
          weeks: <({bool isDeload, double? rpe, double? pct1Rm})>[
            (isDeload: false, rpe: 7.5, pct1Rm: 75),
            (isDeload: false, rpe: 8.0, pct1Rm: 80),
            (isDeload: false, rpe: 8.5, pct1Rm: 85),
            (isDeload: true, rpe: 6.0, pct1Rm: 60),
          ],
        ),
        (
          id: 'ul_effort_6w',
          name: 'Upper/lower by effort 6w',
          description:
              '6-week hypertrophy & strength block guided by RPE 7 → 9 with week 6 deload.',
          weekCount: 6,
          weeks: <({bool isDeload, double? rpe, double? pct1Rm})>[
            (isDeload: false, rpe: 7.0, pct1Rm: null),
            (isDeload: false, rpe: 7.5, pct1Rm: null),
            (isDeload: false, rpe: 8.0, pct1Rm: null),
            (isDeload: false, rpe: 8.5, pct1Rm: null),
            (isDeload: false, rpe: 9.0, pct1Rm: null),
            (isDeload: true, rpe: 6.0, pct1Rm: null),
          ],
        ),
        (
          id: 'linear_5x5_12w',
          name: 'Linear 5×5 12w',
          description:
              '12-week classic linear 5×5 progression with scheduled deloads in weeks 6 and 12.',
          weekCount: 12,
          weeks: <({bool isDeload, double? rpe, double? pct1Rm})>[
            (isDeload: false, rpe: 7.0, pct1Rm: 70),
            (isDeload: false, rpe: 7.5, pct1Rm: 72.5),
            (isDeload: false, rpe: 7.5, pct1Rm: 75),
            (isDeload: false, rpe: 8.0, pct1Rm: 77.5),
            (isDeload: false, rpe: 8.5, pct1Rm: 80),
            (isDeload: true, rpe: 6.0, pct1Rm: 60),
            (isDeload: false, rpe: 8.0, pct1Rm: 80),
            (isDeload: false, rpe: 8.5, pct1Rm: 82.5),
            (isDeload: false, rpe: 8.5, pct1Rm: 85),
            (isDeload: false, rpe: 9.0, pct1Rm: 87.5),
            (isDeload: false, rpe: 9.0, pct1Rm: 90),
            (isDeload: true, rpe: 6.0, pct1Rm: 65),
          ],
        ),
      ];

  Future<void> _loadStarterProgramme(
    BuildContext context,
    ({
      String id,
      String name,
      String description,
      int weekCount,
      List<({bool isDeload, double? rpe, double? pct1Rm})> weeks,
    })
    starter,
  ) async {
    var templates = controller.templates;
    if (templates.isEmpty) {
      final starters = ExerciseCatalog.starterTemplates();
      for (final t in starters) {
        await controller.saveTemplate(t);
      }
      templates = controller.templates;
    }

    final schedule = <int, String>{};
    if (templates.isNotEmpty) {
      if (starter.id == 'ul_effort_6w' && templates.length >= 2) {
        schedule[1] = templates[0].id;
        schedule[2] = templates[1].id;
        schedule[4] = templates[0].id;
        schedule[5] = templates[1].id;
      } else if (starter.id == 'linear_5x5_12w') {
        final five =
            templates
                .where((t) => t.name.contains('5×5') || t.name.contains('5x5'))
                .firstOrNull ??
            templates.first;
        schedule[1] = five.id;
        schedule[3] = five.id;
        schedule[5] = five.id;
      } else {
        schedule[1] = templates[0].id;
        schedule[3] = templates[templates.length > 1 ? 1 : 0].id;
        schedule[5] = templates[templates.length > 2 ? 2 : 0].id;
      }
    }

    final progWeeks = starter.weeks.asMap().entries.map((entry) {
      final idx = entry.key;
      final w = entry.value;
      return ProgrammeWeek(
        weekNumber: idx + 1,
        isDeload: w.isDeload,
        targetRpe: w.rpe,
        liftPercentages: w.pct1Rm != null
            ? <String, double>{'main': w.pct1Rm!}
            : const <String, double>{},
      );
    }).toList();

    final created = Programme.create(
      name: starter.name,
      description: starter.description,
      weekdayToTemplateId: schedule,
      isActive: true,
      weeks: progWeeks,
      currentWeek: 1,
    );
    await controller.saveProgramme(created);
    await controller.activateProgramme(created.id);
    if (context.mounted) {
      showOpenGymUndoToast(context, message: 'Loaded "${starter.name}".');
    }
  }

  Future<void> _createOrEditProgramme(
    BuildContext context, [
    Programme? existing,
  ]) async {
    final nameCtrl = TextEditingController(text: existing?.name ?? '');
    final descCtrl = TextEditingController(text: existing?.description ?? '');
    final schedule = Map<int, String>.from(
      existing?.weekdayToTemplateId ?? const <int, String>{},
    );
    final weeks = List<ProgrammeWeek>.from(
      existing?.weeks ??
          const <ProgrammeWeek>[
            ProgrammeWeek(
              weekNumber: 1,
              targetRpe: 7.5,
              liftPercentages: <String, double>{'main': 75},
            ),
            ProgrammeWeek(
              weekNumber: 2,
              targetRpe: 8.0,
              liftPercentages: <String, double>{'main': 80},
            ),
            ProgrammeWeek(
              weekNumber: 3,
              targetRpe: 8.5,
              liftPercentages: <String, double>{'main': 85},
            ),
            ProgrammeWeek(
              weekNumber: 4,
              isDeload: true,
              targetRpe: 6.0,
              liftPercentages: <String, double>{'main': 60},
            ),
          ],
    );
    int currentWeek = existing?.currentWeek ?? 1;
    final templates = controller.templates;

    final saved = await showDialog<Programme>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) {
          return AlertDialog(
            title: Text(existing == null ? 'New Programme' : 'Edit Programme'),
            content: SizedBox(
              width: 380,
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    TextField(
                      controller: nameCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Programme Name',
                        hintText: 'e.g. PPL 3-Day Split',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: descCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Description (optional)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Text(
                      'Weekly schedule',
                      style: Theme.of(context).textTheme.titleSmall,
                    ),
                    const SizedBox(height: 8),
                    ...List<Widget>.generate(7, (i) {
                      final day = i + 1;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 8),
                        child: DropdownButtonFormField<String?>(
                          initialValue: schedule[day],
                          decoration: InputDecoration(
                            labelText: _weekdayNames[i],
                            isDense: true,
                            border: const OutlineInputBorder(),
                          ),
                          items: <DropdownMenuItem<String?>>[
                            const DropdownMenuItem<String?>(
                              value: null,
                              child: Text('Rest Day'),
                            ),
                            ...templates.map(
                              (t) => DropdownMenuItem<String?>(
                                value: t.id,
                                child: Text(t.name),
                              ),
                            ),
                          ],
                          onChanged: (v) {
                            setDialogState(() {
                              if (v == null) {
                                schedule.remove(day);
                              } else {
                                schedule[day] = v;
                              }
                            });
                          },
                        ),
                      );
                    }),
                    const SizedBox(height: 8),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(
                          'Multi-week block (${weeks.length}w)',
                          style: Theme.of(context).textTheme.titleSmall,
                        ),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            IconButton(
                              icon: const Icon(Icons.remove_circle_outline),
                              onPressed: weeks.length > 1
                                  ? () => setDialogState(() {
                                      weeks.removeLast();
                                      if (currentWeek > weeks.length) {
                                        currentWeek = weeks.length;
                                      }
                                    })
                                  : null,
                            ),
                            IconButton(
                              icon: const Icon(Icons.add_circle_outline),
                              onPressed: () => setDialogState(() {
                                weeks.add(
                                  ProgrammeWeek(
                                    weekNumber: weeks.length + 1,
                                    targetRpe: 8.0,
                                    liftPercentages: const <String, double>{
                                      'main': 80,
                                    },
                                  ),
                                );
                              }),
                            ),
                          ],
                        ),
                      ],
                    ),
                    ...weeks.asMap().entries.map((entry) {
                      final idx = entry.key;
                      final w = entry.value;
                      final pct = w.liftPercentages['main'] ?? 75;
                      return Card(
                        margin: const EdgeInsets.only(bottom: 6),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            children: <Widget>[
                              Text(
                                'W${w.weekNumber}',
                                style: Theme.of(context).textTheme.labelLarge,
                              ),
                              const SizedBox(width: 8),
                              Expanded(
                                child: DropdownButton<double>(
                                  isDense: true,
                                  value:
                                      <double>[
                                        50,
                                        60,
                                        65,
                                        70,
                                        72.5,
                                        75,
                                        77.5,
                                        80,
                                        82.5,
                                        85,
                                        87.5,
                                        90,
                                        95,
                                      ].contains(pct)
                                      ? pct
                                      : 75,
                                  items:
                                      const <double>[
                                            50,
                                            60,
                                            65,
                                            70,
                                            72.5,
                                            75,
                                            77.5,
                                            80,
                                            82.5,
                                            85,
                                            87.5,
                                            90,
                                            95,
                                          ]
                                          .map(
                                            (p) => DropdownMenuItem<double>(
                                              value: p,
                                              child: Text(
                                                '${p.toStringAsFixed(p % 1 == 0 ? 0 : 1)}% 1RM',
                                              ),
                                            ),
                                          )
                                          .toList(),
                                  onChanged: (v) {
                                    if (v == null) return;
                                    setDialogState(() {
                                      weeks[idx] = w.copyWith(
                                        liftPercentages: <String, double>{
                                          'main': v,
                                        },
                                      );
                                    });
                                  },
                                ),
                              ),
                              const SizedBox(width: 6),
                              DropdownButton<double?>(
                                isDense: true,
                                value:
                                    const <double>[
                                      6.0,
                                      6.5,
                                      7.0,
                                      7.5,
                                      8.0,
                                      8.5,
                                      9.0,
                                      9.5,
                                    ].contains(w.targetRpe)
                                    ? w.targetRpe
                                    : null,
                                hint: const Text('RPE'),
                                items:
                                    const <double>[
                                          6.0,
                                          6.5,
                                          7.0,
                                          7.5,
                                          8.0,
                                          8.5,
                                          9.0,
                                          9.5,
                                        ]
                                        .map(
                                          (r) => DropdownMenuItem<double?>(
                                            value: r,
                                            child: Text('RPE $r'),
                                          ),
                                        )
                                        .toList(),
                                onChanged: (v) {
                                  setDialogState(() {
                                    weeks[idx] = w.copyWith(targetRpe: v);
                                  });
                                },
                              ),
                              const SizedBox(width: 4),
                              FilterChip(
                                label: const Text('Deload'),
                                selected: w.isDeload,
                                visualDensity: VisualDensity.compact,
                                onSelected: (v) => setDialogState(() {
                                  weeks[idx] = w.copyWith(isDeload: v);
                                }),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ),
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () {
                  final name = nameCtrl.text.trim();
                  if (name.isEmpty) return;
                  final result = existing != null
                      ? existing.copyWith(
                          name: name,
                          description: descCtrl.text.trim(),
                          weekdayToTemplateId: schedule,
                          weeks: weeks,
                          currentWeek: currentWeek.clamp(1, weeks.length),
                        )
                      : Programme.create(
                          name: name,
                          description: descCtrl.text.trim(),
                          weekdayToTemplateId: schedule,
                          isActive: controller.programmes.isEmpty,
                          weeks: weeks,
                          currentWeek: 1,
                        );
                  Navigator.of(dialogContext).pop(result);
                },
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );

    if (saved != null) {
      await controller.saveProgramme(saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final programmes = controller.programmes;
        final templatesById = <String, String>{
          for (final t in controller.templates) t.id: t.name,
        };

        return Scaffold(
          appBar: AppBar(title: const Text('Programmes')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 16, 16, 88),
            children: <Widget>[
              if (programmes.isEmpty)
                Card(
                  margin: const EdgeInsets.only(bottom: 16),
                  child: Padding(
                    padding: const EdgeInsets.all(20),
                    child: Text(
                      'No programmes yet. Pick a starter programme below or tap + to build your own block.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              else
                ...programmes.map((p) {
                  final totalWeeks = p.weeks.length;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 12),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  p.name,
                                  style: theme.textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              if (p.isActive)
                                Chip(
                                  label: Text(
                                    'Active',
                                    style: theme.textTheme.labelSmall,
                                  ),
                                  visualDensity: VisualDensity.compact,
                                )
                              else
                                TextButton(
                                  onPressed: () =>
                                      controller.activateProgramme(p.id),
                                  child: const Text('Activate'),
                                ),
                              IconButton(
                                icon: const Icon(Icons.edit_outlined),
                                onPressed: () =>
                                    _createOrEditProgramme(context, p),
                              ),
                              IconButton(
                                icon: const Icon(Icons.delete_outline),
                                onPressed: () =>
                                    controller.deleteProgramme(p.id),
                              ),
                            ],
                          ),
                          if (p.description.isNotEmpty) ...<Widget>[
                            Text(
                              p.description,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                            const SizedBox(height: 6),
                          ],
                          if (totalWeeks > 0) ...<Widget>[
                            Row(
                              children: <Widget>[
                                Text(
                                  'Week ${p.currentWeek.clamp(1, totalWeeks)} of $totalWeeks',
                                  style: theme.textTheme.labelLarge?.copyWith(
                                    color: colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                const Spacer(),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.chevron_left),
                                  onPressed: p.currentWeek > 1
                                      ? () => controller.saveProgramme(
                                          p.copyWith(
                                            currentWeek: p.currentWeek - 1,
                                          ),
                                        )
                                      : null,
                                ),
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(Icons.chevron_right),
                                  onPressed: p.currentWeek < totalWeeks
                                      ? () => controller.saveProgramme(
                                          p.copyWith(
                                            currentWeek: p.currentWeek + 1,
                                          ),
                                        )
                                      : null,
                                ),
                              ],
                            ),
                            const SizedBox(height: 4),
                            Wrap(
                              spacing: 6,
                              runSpacing: 6,
                              children: p.weeks.map((w) {
                                final isCurrent = w.weekNumber == p.currentWeek;
                                final pct = w.liftPercentages['main'];
                                final parts = <String>[
                                  'W${w.weekNumber}',
                                  if (w.isDeload) 'Deload',
                                  if (pct != null)
                                    '${pct.toStringAsFixed(pct % 1 == 0 ? 0 : 1)}%',
                                  if (w.targetRpe != null) 'RPE ${w.targetRpe}',
                                ];
                                return Chip(
                                  visualDensity: VisualDensity.compact,
                                  backgroundColor: isCurrent
                                      ? colorScheme.primaryContainer
                                      : w.isDeload
                                      ? colorScheme.tertiaryContainer
                                      : null,
                                  label: Text(
                                    parts.join(' · '),
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      fontWeight: isCurrent
                                          ? FontWeight.w700
                                          : null,
                                    ),
                                  ),
                                );
                              }).toList(),
                            ),
                            const SizedBox(height: 8),
                          ],
                          ...p.weekdayToTemplateId.entries.map((e) {
                            final dayName =
                                _weekdayNames[(e.key - 1).clamp(0, 6)];
                            final routineName =
                                templatesById[e.value] ?? 'Routine';
                            return Text(
                              '$dayName: $routineName',
                              style: theme.textTheme.bodySmall,
                            );
                          }),
                        ],
                      ),
                    ),
                  );
                }),
              const SizedBox(height: 8),
              Text(
                'Starter programmes',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              ..._starterProgrammes.map(
                (sp) => Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: CircleAvatar(
                      backgroundColor: colorScheme.primaryContainer,
                      foregroundColor: colorScheme.onPrimaryContainer,
                      child: Text(
                        '${sp.weekCount}w',
                        style: theme.textTheme.labelMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    title: Text(sp.name),
                    subtitle: Text(sp.description),
                    trailing: FilledButton.tonal(
                      onPressed: () => _loadStarterProgramme(context, sp),
                      child: const Text('Start'),
                    ),
                  ),
                ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _createOrEditProgramme(context),
            icon: const Icon(Icons.add),
            label: const Text('New Programme'),
          ),
        );
      },
    );
  }
}
