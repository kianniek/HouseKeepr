import 'package:flutter/material.dart';

import '../../models/server_connection.dart';
import '../../state/open_gym_controller.dart';
import '../../state/progression_service.dart';

/// Fine-tuning settings: default progression policy, deload cadence,
/// timed holds behaviour, and workout action button toggles.
class FineTuningSettingsPage extends StatelessWidget {
  const FineTuningSettingsPage({super.key, required this.controller});

  final OpenGymController controller;

  static const Map<String, String> _workoutButtonLabels = <String, String>{
    'addSet': 'Show "+ Add Set" button',
    'plateCalc': 'Show Plate Calculator button',
    'warmup': 'Show Warm-up ramp button',
    'swap': 'Show Swap Exercise button',
    'notes': 'Show Exercise Notes button',
  };

  Map<String, bool> _buttonToggles(OpenGymPreferences prefs) {
    final raw = prefs.liveWidgetConfig['workoutButtons'];
    final result = <String, bool>{
      for (final k in _workoutButtonLabels.keys) k: true,
    };
    if (raw is Map) {
      for (final entry in raw.entries) {
        if (entry.value is bool) {
          result[entry.key.toString()] = entry.value as bool;
        }
      }
    }
    return result;
  }

  Future<void> _setButtonToggle(
    OpenGymPreferences prefs,
    String key,
    bool value,
  ) async {
    final nextButtons = _buttonToggles(prefs)..[key] = value;
    final nextConfig = Map<String, dynamic>.from(prefs.liveWidgetConfig)
      ..['workoutButtons'] = nextButtons;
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
        final defaultProg =
            (prefs.liveWidgetConfig['defaultProgression'] as String?) ??
            'double';
        final selectedPolicy = ProgressionService.policies.any(
          (p) => p.key == defaultProg,
        )
            ? defaultProg
            : 'double';
        final policyInfo = ProgressionService.policies.firstWhere(
          (p) => p.key == selectedPolicy,
        );
        final buttons = _buttonToggles(prefs);

        return Scaffold(
          appBar: AppBar(title: const Text('Fine-tuning')),
          body: ListView(
            children: <Widget>[
              ListTile(
                title: const Text('Default progression'),
                subtitle: Text(policyInfo.title),
                trailing: DropdownButton<String>(
                  value: selectedPolicy,
                  items: ProgressionService.policies
                      .map(
                        (p) => DropdownMenuItem<String>(
                          value: p.key,
                          child: Text(p.title),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v == null) return;
                    final nextConfig = Map<String, dynamic>.from(
                      prefs.liveWidgetConfig,
                    )..['defaultProgression'] = v;
                    controller.savePreferences(
                      prefs.copyWith(liveWidgetConfig: nextConfig),
                    );
                  },
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: Text(
                  policyInfo.description,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: Theme.of(context).colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              const Divider(),
              ListTile(
                title: const Text('Deload weeks'),
                subtitle: Text(
                  prefs.deloadWeeks <= 0
                      ? 'Off'
                      : 'Every ${prefs.deloadWeeks} weeks',
                ),
                trailing: DropdownButton<int>(
                  value: const <int>[0, 4, 5, 6, 8, 10, 12].contains(
                    prefs.deloadWeeks,
                  )
                      ? prefs.deloadWeeks
                      : 6,
                  items: const <int>[0, 4, 5, 6, 8, 10, 12]
                      .map(
                        (w) => DropdownMenuItem<int>(
                          value: w,
                          child: Text(w == 0 ? 'Off' : 'Every $w wks'),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      controller.savePreferences(
                        prefs.copyWith(deloadWeeks: v),
                      );
                    }
                  },
                ),
              ),
              SwitchListTile(
                title: const Text('Suggest deload'),
                subtitle: const Text(
                  'Prompt when fatigue or deload cadence indicates a lighter week',
                ),
                value: prefs.suggestDeload,
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(suggestDeload: v),
                ),
              ),
              const Divider(),
              SwitchListTile(
                title: const Text('Keep timing after target'),
                subtitle: const Text(
                  'Continue counting up once a timed hold reaches its target',
                ),
                value: prefs.keepTimingAfterTarget,
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(keepTimingAfterTarget: v),
                ),
              ),
              SwitchListTile(
                title: const Text('Timed holds start by themselves'),
                subtitle: const Text(
                  'Auto-start the hold timer when you select a timed set',
                ),
                value: prefs.timedHoldsAutoStart,
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(timedHoldsAutoStart: v),
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  'Workout Buttons',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
              for (final entry in _workoutButtonLabels.entries)
                SwitchListTile(
                  title: Text(entry.value),
                  value: buttons[entry.key] ?? true,
                  onChanged: (v) => _setButtonToggle(prefs, entry.key, v),
                ),
            ],
          ),
        );
      },
    );
  }
}
