import 'package:flutter/material.dart';

import '../../models/server_connection.dart';
import '../../state/open_gym_controller.dart';
import 'fine_tuning_settings_page.dart';
import 'live_widget_settings_page.dart';

/// Workout behaviour, timers, effort rating, trophies, layout, and animations.
class WorkoutSettingsPage extends StatelessWidget {
  const WorkoutSettingsPage({super.key, required this.controller});

  final OpenGymController controller;

  Map<String, dynamic> _uiMap(OpenGymPreferences prefs) {
    final raw = prefs.liveWidgetConfig['workoutUi'];
    if (raw is Map) return Map<String, dynamic>.from(raw);
    return <String, dynamic>{};
  }

  Future<void> _setUiFlag(
    OpenGymPreferences prefs,
    String key,
    bool value,
  ) async {
    final ui = _uiMap(prefs)..[key] = value;
    final nextConfig = Map<String, dynamic>.from(prefs.liveWidgetConfig)
      ..['workoutUi'] = ui;
    await controller.savePreferences(
      prefs.copyWith(liveWidgetConfig: nextConfig),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final prefs = controller.preferences;
        final ui = _uiMap(prefs);
        final autoWarmups = prefs.modules['warmup_sets'] ?? true;
        final startButton = (ui['startButton'] as bool?) ?? true;
        final previewBeforeStarting =
            (ui['previewBeforeStarting'] as bool?) ?? true;
        final weighInBeforeWorkouts =
            (ui['weighInBeforeWorkouts'] as bool?) ?? false;

        return Scaffold(
          appBar: AppBar(title: const Text('Workout')),
          body: ListView(
            children: <Widget>[
              const _SectionHeader('Rest Timers & Warm-ups'),
              _IntDropdownTile(
                title: 'Rest timer',
                subtitle: 'Default rest after a working set',
                value: prefs.defaultRestSeconds,
                options: const <int>[30, 45, 60, 90, 120, 150, 180, 240, 300],
                format: (v) => '${v}s',
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(defaultRestSeconds: v),
                ),
              ),
              _IntDropdownTile(
                title: 'Rest between warm-ups',
                subtitle: 'Rest timer after warm-up sets',
                value: prefs.restBetweenWarmups,
                options: const <int>[0, 15, 30, 45, 60, 90, 120],
                format: (v) => v == 0 ? 'Off' : '${v}s',
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(restBetweenWarmups: v),
                ),
              ),
              _IntDropdownTile(
                title: 'Rest before next',
                subtitle: 'Rest when moving to the next exercise',
                value: prefs.restBeforeNextExercise,
                options: const <int>[0, 30, 60, 90, 120, 150, 180],
                format: (v) => v == 0 ? 'Off' : '${v}s',
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(restBeforeNextExercise: v),
                ),
              ),
              _IntDropdownTile(
                title: 'Rest-pause rest',
                subtitle: 'Micro-rest between rest-pause clusters',
                value: prefs.restPauseSeconds,
                options: const <int>[10, 15, 20, 25, 30, 45],
                format: (v) => '${v}s',
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(restPauseSeconds: v),
                ),
              ),
              SwitchListTile(
                title: const Text('Automatic warm-ups'),
                subtitle: const Text(
                  'Suggest ramp-up warm-up sets for heavy compound lifts',
                ),
                value: autoWarmups,
                onChanged: (v) {
                  final nextModules = Map<String, bool>.from(prefs.modules)
                    ..['warmup_sets'] = v;
                  controller.savePreferences(
                    prefs.copyWith(modules: nextModules),
                  );
                },
              ),
              const Divider(),
              const _SectionHeader('Effort & Records'),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Effort per set',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        segments: const <ButtonSegment<String>>[
                          ButtonSegment<String>(value: 'off', label: Text('Off')),
                          ButtonSegment<String>(value: 'rir', label: Text('RIR')),
                          ButtonSegment<String>(value: 'rpe', label: Text('RPE')),
                        ],
                        selected: <String>{prefs.effortMode},
                        onSelectionChanged: (sel) => controller.savePreferences(
                          prefs.copyWith(effortMode: sel.first),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SwitchListTile(
                title: const Text('Rate warm-ups too'),
                subtitle: const Text('Show RIR/RPE selector on warm-up sets'),
                value: prefs.rateWarmupsToo,
                onChanged: prefs.effortMode == 'off'
                    ? null
                    : (v) => controller.savePreferences(
                        prefs.copyWith(rateWarmupsToo: v),
                      ),
              ),
              SwitchListTile(
                title: const Text('Compare sets with last time'),
                subtitle: const Text(
                  'Display previous session weight and reps inline',
                ),
                value: prefs.compareSetsWithLastTime,
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(compareSetsWithLastTime: v),
                ),
              ),
              SwitchListTile(
                title: const Text('Record trophies'),
                subtitle: const Text('Highlight new personal records on sets'),
                value: prefs.recordTrophies,
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(recordTrophies: v),
                ),
              ),
              SwitchListTile(
                title: const Text('Cheer on a record'),
                subtitle: const Text('Show celebration banner when beating a PR'),
                value: prefs.cheerOnRecord,
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(cheerOnRecord: v),
                ),
              ),
              SwitchListTile(
                title: const Text('How close to a record'),
                subtitle: const Text(
                  'Show reps/weight needed to beat your best set',
                ),
                value: prefs.howCloseToRecord,
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(howCloseToRecord: v),
                ),
              ),
              const Divider(),
              const _SectionHeader('Layout & Session Flow'),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Layout',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        segments: const <ButtonSegment<String>>[
                          ButtonSegment<String>(
                            value: 'cards',
                            label: Text('Cards'),
                          ),
                          ButtonSegment<String>(
                            value: 'list',
                            label: Text('List'),
                          ),
                          ButtonSegment<String>(
                            value: 'compact',
                            label: Text('Compact'),
                          ),
                          ButtonSegment<String>(
                            value: 'focus',
                            label: Text('Focus'),
                          ),
                        ],
                        selected: <String>{prefs.workoutLayout},
                        onSelectionChanged: (sel) => controller.savePreferences(
                          prefs.copyWith(workoutLayout: sel.first),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              SwitchListTile(
                title: const Text('Collapse completed'),
                subtitle: const Text(
                  'Collapse exercises once all sets are checked off',
                ),
                value: prefs.collapseCompleted,
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(collapseCompleted: v),
                ),
              ),
              SwitchListTile(
                title: const Text('Skip completed'),
                subtitle: const Text(
                  'Jump past finished exercises when advancing',
                ),
                value: prefs.skipCompleted,
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(skipCompleted: v),
                ),
              ),
              SwitchListTile(
                title: const Text('Next exercise when rest ends'),
                subtitle: const Text(
                  'Automatically focus the next exercise after rest',
                ),
                value: prefs.nextExerciseWhenRestEnds,
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(nextExerciseWhenRestEnds: v),
                ),
              ),
              SwitchListTile(
                title: const Text('Start button'),
                subtitle: const Text('Show quick-start button on routine cards'),
                value: startButton,
                onChanged: (v) => _setUiFlag(prefs, 'startButton', v),
              ),
              SwitchListTile(
                title: const Text('Preview before starting'),
                subtitle: const Text(
                  'Review exercises and targets before starting timer',
                ),
                value: previewBeforeStarting,
                onChanged: (v) => _setUiFlag(prefs, 'previewBeforeStarting', v),
              ),
              SwitchListTile(
                title: const Text('Weigh in before workouts'),
                subtitle: const Text(
                  'Prompt for today\'s body weight before starting',
                ),
                value: weighInBeforeWorkouts,
                onChanged: (v) => _setUiFlag(prefs, 'weighInBeforeWorkouts', v),
              ),
              SwitchListTile(
                title: const Text('Keep screen awake'),
                subtitle: const Text(
                  'Prevent display sleep during an active workout',
                ),
                value: prefs.keepScreenAwake,
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(keepScreenAwake: v),
                ),
              ),
              SwitchListTile(
                title: const Text('Swipe actions'),
                subtitle: const Text(
                  'Enable swipe gestures on sets and routine rows',
                ),
                value: prefs.swipeActionsEnabled,
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(swipeActionsEnabled: v),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Exercise animations',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        segments: const <ButtonSegment<String>>[
                          ButtonSegment<String>(
                            value: 'full',
                            label: Text('Full'),
                          ),
                          ButtonSegment<String>(
                            value: 'small',
                            label: Text('Small'),
                          ),
                          ButtonSegment<String>(
                            value: 'hidden',
                            label: Text('Hidden'),
                          ),
                        ],
                        selected: <String>{prefs.exerciseAnimationSize},
                        onSelectionChanged: (sel) => controller.savePreferences(
                          prefs.copyWith(exerciseAnimationSize: sel.first),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(),
              ListTile(
                leading: const Icon(Icons.widgets_outlined),
                title: const Text('Live widget'),
                subtitle: const Text(
                  'Lock screen & notification workout card options',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        LiveWidgetSettingsPage(controller: controller),
                  ),
                ),
              ),
              ListTile(
                leading: const Icon(Icons.tune_outlined),
                title: const Text('Fine-tuning'),
                subtitle: const Text(
                  'Progression defaults, deloads, timed holds & buttons',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        FineTuningSettingsPage(controller: controller),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _IntDropdownTile extends StatelessWidget {
  const _IntDropdownTile({
    required this.title,
    required this.subtitle,
    required this.value,
    required this.options,
    required this.format,
    required this.onChanged,
  });

  final String title;
  final String subtitle;
  final int value;
  final List<int> options;
  final String Function(int) format;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final effective = options.contains(value) ? value : options.first;
    return ListTile(
      title: Text(title),
      subtitle: Text(subtitle),
      trailing: DropdownButton<int>(
        value: effective,
        items: options
            .map(
              (o) => DropdownMenuItem<int>(value: o, child: Text(format(o))),
            )
            .toList(),
        onChanged: (v) {
          if (v != null) onChanged(v);
        },
      ),
    );
  }
}
