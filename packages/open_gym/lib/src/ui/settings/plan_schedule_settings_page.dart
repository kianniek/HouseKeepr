import 'package:flutter/material.dart';

import '../../data/exercise_catalog.dart';
import '../../models/server_connection.dart';
import '../../state/open_gym_controller.dart';

/// Plan & schedule settings: Fixed Week vs Rotation, week start day,
/// 13-muscle weekly MEV-MRV set targets, and starter plan loader.
class PlanScheduleSettingsPage extends StatelessWidget {
  const PlanScheduleSettingsPage({super.key, required this.controller});

  final OpenGymController controller;

  static const List<({String key, String label})> _muscles =
      <({String key, String label})>[
        (key: 'chest', label: 'Chest'),
        (key: 'back', label: 'Back'),
        (key: 'shoulders', label: 'Shoulders'),
        (key: 'biceps', label: 'Biceps'),
        (key: 'triceps', label: 'Triceps'),
        (key: 'forearms', label: 'Forearms'),
        (key: 'quads', label: 'Quads'),
        (key: 'hamstrings', label: 'Hamstrings'),
        (key: 'glutes', label: 'Glutes'),
        (key: 'calves', label: 'Calves'),
        (key: 'abs', label: 'Abs'),
        (key: 'traps', label: 'Traps'),
        (key: 'lower_back', label: 'Lower Back'),
      ];

  Future<void> _showStarterPlansSheet(BuildContext context) async {
    final plans = ExerciseCatalog.starterPlans();
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.65,
        minChildSize: 0.4,
        maxChildSize: 0.9,
        builder: (_, scrollCtrl) => Column(
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Row(
                children: <Widget>[
                  Text(
                    'Load starter plan',
                    style: Theme.of(sheetCtx).textTheme.titleLarge,
                  ),
                  const Spacer(),
                  IconButton(
                    icon: const Icon(Icons.close),
                    onPressed: () => Navigator.of(sheetCtx).pop(),
                  ),
                ],
              ),
            ),
            const Divider(height: 1),
            Expanded(
              child: ListView.builder(
                controller: scrollCtrl,
                itemCount: plans.length,
                itemBuilder: (_, i) {
                  final plan = plans[i];
                  return ListTile(
                    title: Text(plan.title),
                    subtitle: Text(
                      '${plan.subtitle} • ${plan.templates.length} routines',
                    ),
                    trailing: FilledButton.tonal(
                      onPressed: () async {
                        await controller.loadStarterPlan(
                          plan.templates,
                          weekdayMap: plan.weeklySchedule,
                        );
                        if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                        if (context.mounted) {
                          ScaffoldMessenger.of(context).showSnackBar(
                            SnackBar(
                              content: Text('Loaded "${plan.title}".'),
                            ),
                          );
                        }
                      },
                      child: const Text('Load'),
                    ),
                  );
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editMuscleRanges(
    BuildContext context,
    OpenGymPreferences prefs,
  ) async {
    final draft = <String, List<int>>{
      for (final m in _muscles)
        m.key: List<int>.from(
          prefs.weeklyMuscleRanges[m.key] ??
              OpenGymPreferences.defaultWeeklyMuscleRanges[m.key] ??
              const <int>[8, 16],
        ),
    };

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) => DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.85,
          minChildSize: 0.5,
          maxChildSize: 0.95,
          builder: (_, scrollCtrl) => Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 8, 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        'Weekly sets per muscle (MEV–MRV)',
                        style: Theme.of(ctx).textTheme.titleMedium,
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        setSheetState(() {
                          for (final m in _muscles) {
                            draft[m.key] = List<int>.from(
                              OpenGymPreferences.defaultWeeklyMuscleRanges[
                                      m.key] ??
                                  const <int>[8, 16],
                            );
                          }
                        });
                      },
                      child: const Text('Reset'),
                    ),
                    FilledButton(
                      onPressed: () async {
                        await controller.savePreferences(
                          prefs.copyWith(weeklyMuscleRanges: draft),
                        );
                        if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                      },
                      child: const Text('Save'),
                    ),
                  ],
                ),
              ),
              const Divider(height: 1),
              Expanded(
                child: ListView.builder(
                  controller: scrollCtrl,
                  itemCount: _muscles.length,
                  itemBuilder: (_, i) {
                    final m = _muscles[i];
                    final range = draft[m.key] ?? <int>[8, 16];
                    final minVal = range[0].clamp(0, 30).toDouble();
                    final maxVal = range[1].clamp(minVal.toInt(), 35).toDouble();
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 4,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: <Widget>[
                              Text(
                                m.label,
                                style: Theme.of(ctx).textTheme.titleSmall,
                              ),
                              Text(
                                '${minVal.toInt()}–${maxVal.toInt()} sets/wk',
                                style: Theme.of(ctx).textTheme.bodySmall,
                              ),
                            ],
                          ),
                          RangeSlider(
                            values: RangeValues(minVal, maxVal),
                            min: 0,
                            max: 35,
                            divisions: 35,
                            labels: RangeLabels(
                              '${minVal.toInt()}',
                              '${maxVal.toInt()}',
                            ),
                            onChanged: (values) {
                              setSheetState(() {
                                draft[m.key] = <int>[
                                  values.start.round(),
                                  values.end.round(),
                                ];
                              });
                            },
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final prefs = controller.preferences;
        final trainingMode = prefs.trainingMode == 'rotation'
            ? 'rotation'
            : 'fixed_week';
        final weekStart = const <int>[1, 7, 6].contains(prefs.weekStartsOn)
            ? prefs.weekStartsOn
            : 1;

        return Scaffold(
          appBar: AppBar(title: const Text('Plan & schedule')),
          body: ListView(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'How you train',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        segments: const <ButtonSegment<String>>[
                          ButtonSegment<String>(
                            value: 'fixed_week',
                            label: Text('Fixed Week'),
                          ),
                          ButtonSegment<String>(
                            value: 'rotation',
                            label: Text('Rotation'),
                          ),
                        ],
                        selected: <String>{trainingMode},
                        onSelectionChanged: (sel) => controller.savePreferences(
                          prefs.copyWith(trainingMode: sel.first),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Week starts on',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<int>(
                        segments: const <ButtonSegment<int>>[
                          ButtonSegment<int>(value: 1, label: Text('Monday')),
                          ButtonSegment<int>(value: 7, label: Text('Sunday')),
                          ButtonSegment<int>(value: 6, label: Text('Saturday')),
                        ],
                        selected: <int>{weekStart},
                        onSelectionChanged: (sel) => controller.savePreferences(
                          prefs.copyWith(weekStartsOn: sel.first),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.fitness_center_outlined),
                title: const Text('Weekly sets per muscle'),
                subtitle: const Text(
                  'Configure MEV–MRV target ranges for 13 muscle groups',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _editMuscleRanges(context, prefs),
              ),
              ListTile(
                leading: const Icon(Icons.playlist_add_outlined),
                title: const Text('Load starter plan'),
                subtitle: const Text(
                  'Add PPL, Upper/Lower, 5×5, or Away-from-gym routines',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _showStarterPlansSheet(context),
              ),
            ],
          ),
        );
      },
    );
  }
}
