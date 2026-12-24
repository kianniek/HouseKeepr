import 'package:flutter/material.dart';

import '../../models/server_connection.dart';
import '../../state/open_gym_controller.dart';

/// Modules settings: 12 feature switches + "Start from Everything".
class ModulesSettingsPage extends StatelessWidget {
  const ModulesSettingsPage({super.key, required this.controller});

  final OpenGymController controller;

  static const List<({String key, String title, String subtitle})> _moduleMeta =
      <({String key, String title, String subtitle})>[
        (
          key: 'warmup_sets',
          title: 'Warm-up sets',
          subtitle: 'Automatic ramp-up warm-up sets before working sets',
        ),
        (
          key: 'rest_timer',
          title: 'Rest timer',
          subtitle: 'Countdown timer and alerts between sets',
        ),
        (
          key: 'progression',
          title: 'Smart progression',
          subtitle: 'Auto-prescribed weight and rep targets each session',
        ),
        (
          key: 'personal_records',
          title: 'Personal records',
          subtitle: 'Track weight, rep, e1RM, and volume trophies',
        ),
        (
          key: 'body_tracking',
          title: 'Body weight tracking',
          subtitle: 'Daily weigh-ins and trend smoothing',
        ),
        (
          key: 'measurements',
          title: 'Body measurements',
          subtitle: 'Tape measurements and body composition tracking',
        ),
        (
          key: 'progress_photos',
          title: 'Progress photos',
          subtitle: 'Private on-device physique photo log',
        ),
        (
          key: 'skill_ladders',
          title: 'Skill ladders',
          subtitle: 'Bodyweight & calisthenics progression rungs',
        ),
        (
          key: 'plate_calculator',
          title: 'Plate calculator',
          subtitle: 'Per-side barbell plate breakdown',
        ),
        (
          key: 'structural_balance',
          title: 'Structural balance',
          subtitle: 'Push/pull and upper/lower ratio diagnostics',
        ),
        (
          key: 'fatigue_recovery',
          title: 'Fatigue & recovery',
          subtitle: 'ACWR workload ratio and deload nudges',
        ),
        (
          key: 'health_connect',
          title: 'Health Connect',
          subtitle: 'Sync workouts and body metrics with Android Health Connect',
        ),
      ];

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final prefs = controller.preferences;
        return Scaffold(
          appBar: AppBar(title: const Text('Modules')),
          body: ListView(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.all(16),
                child: FilledButton.tonalIcon(
                  icon: const Icon(Icons.done_all),
                  label: const Text('Start from Everything'),
                  onPressed: () {
                    final allOn = <String, bool>{
                      for (final k in OpenGymPreferences.defaultModules.keys)
                        k: true,
                    };
                    controller.savePreferences(prefs.copyWith(modules: allOn));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(content: Text('All 12 modules enabled.')),
                    );
                  },
                ),
              ),
              const Divider(height: 1),
              for (final m in _moduleMeta)
                SwitchListTile(
                  title: Text(m.title),
                  subtitle: Text(m.subtitle),
                  value: prefs.modules[m.key] ?? true,
                  onChanged: (v) {
                    final next = Map<String, bool>.from(prefs.modules)
                      ..[m.key] = v;
                    controller.savePreferences(prefs.copyWith(modules: next));
                  },
                ),
            ],
          ),
        );
      },
    );
  }
}
