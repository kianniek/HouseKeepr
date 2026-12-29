import 'package:flutter/material.dart';

import '../../models/server_connection.dart';
import '../../state/analytics_service.dart';
import '../../state/open_gym_controller.dart';

/// Look & Home settings: streak freezes, sick & travel weeks, motion,
/// body diagram / exercise drawings sex, and Home tab card toggles.
class LookHomeSettingsPage extends StatelessWidget {
  const LookHomeSettingsPage({super.key, required this.controller});

  final OpenGymController controller;

  static const List<String> _defaultHomeCardOrder = <String>[
    'body_weight',
    'body_measurements',
    'streak',
  ];

  static const Map<String, String> _homeCardLabels = <String, String>{
    'body_weight': 'Body weight trend card',
    'body_measurements': 'Body measurements card',
    'streak': 'Streak & consistency card',
  };

  List<({String id, String state})> _homeCardConfigs(OpenGymPreferences prefs) {
    final raw = prefs.liveWidgetConfig['homeCards'];
    final seen = <String>{};
    final result = <({String id, String state})>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          final id = item['id'] as String?;
          final state = (item['state'] as String?) ?? 'shown';
          if (id != null &&
              _defaultHomeCardOrder.contains(id) &&
              seen.add(id)) {
            result.add((id: id, state: state));
          }
        }
      }
    }
    for (final id in _defaultHomeCardOrder) {
      if (seen.add(id)) {
        result.add((id: id, state: 'shown'));
      }
    }
    return result;
  }

  Future<void> _setHomeCard(
    OpenGymPreferences prefs,
    String key,
    bool visible,
  ) async {
    final configs = _homeCardConfigs(prefs);
    final updated = configs
        .map(
          (c) =>
              c.id == key ? (id: c.id, state: visible ? 'shown' : 'hidden') : c,
        )
        .toList();
    final nextConfig = Map<String, dynamic>.from(prefs.liveWidgetConfig)
      ..['homeCards'] = updated
          .map((c) => <String, String>{'id': c.id, 'state': c.state})
          .toList();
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
        final reduceMotion =
            (prefs.liveWidgetConfig['reduceMotion'] as bool?) ?? false;
        final diagramSex =
            (prefs.liveWidgetConfig['bodyDiagramSex'] as String?) ??
            (prefs.aboutYouSex == 'female' ? 'female' : 'male');
        final sickCount =
            const <int>[0, 2, 4, 6].contains(prefs.sickTravelWeeks.length)
            ? prefs.sickTravelWeeks.length
            : (prefs.sickTravelWeeks.isEmpty ? 0 : 2);
        final homeCardConfigs = _homeCardConfigs(prefs);
        final homeCardStates = <String, String>{
          for (final c in homeCardConfigs) c.id: c.state,
        };
        final currentWeekKey = OpenGymAnalyticsService.weekKeyFor(
          DateTime.now(),
          weekStartsOn: prefs.weekStartsOn,
        );

        return Scaffold(
          appBar: AppBar(title: const Text('Look & Home')),
          body: ListView(
            children: <Widget>[
              ListTile(
                leading: const Icon(Icons.ac_unit_outlined),
                title: const Text('Streak freezes'),
                subtitle: Text(
                  prefs.streakFreezes.isEmpty
                      ? 'No active streak freezes'
                      : 'Protected weeks: ${prefs.streakFreezes.join(', ')}',
                ),
                trailing: TextButton(
                  onPressed: () {
                    if (prefs.streakFreezes.contains(currentWeekKey)) {
                      final next = List<String>.from(prefs.streakFreezes)
                        ..remove(currentWeekKey);
                      controller.savePreferences(
                        prefs.copyWith(streakFreezes: next),
                      );
                    } else {
                      final next = <String>[
                        ...prefs.streakFreezes,
                        currentWeekKey,
                      ];
                      controller.savePreferences(
                        prefs.copyWith(streakFreezes: next),
                      );
                    }
                  },
                  child: Text(
                    prefs.streakFreezes.contains(currentWeekKey)
                        ? 'Unfreeze this week'
                        : 'Freeze this week',
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Sick and travel weeks',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Pause streak requirements for upcoming weeks',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: Theme.of(context).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<int>(
                        segments: const <ButtonSegment<int>>[
                          ButtonSegment<int>(value: 0, label: Text('Off')),
                          ButtonSegment<int>(value: 2, label: Text('2')),
                          ButtonSegment<int>(value: 4, label: Text('4')),
                          ButtonSegment<int>(value: 6, label: Text('6')),
                        ],
                        selected: <int>{sickCount},
                        onSelectionChanged: (sel) {
                          final count = sel.first;
                          final now = DateTime.now();
                          final weeks = List<String>.generate(
                            count,
                            (i) => OpenGymAnalyticsService.weekKeyFor(
                              now.add(Duration(days: i * 7)),
                              weekStartsOn: prefs.weekStartsOn,
                            ),
                          );
                          controller.savePreferences(
                            prefs.copyWith(sickTravelWeeks: weeks),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(),
              SwitchListTile(
                title: const Text('Motion'),
                subtitle: const Text(
                  'Reduce transitions and celebratory animations',
                ),
                value: !reduceMotion,
                onChanged: (v) {
                  final nextConfig = Map<String, dynamic>.from(
                    prefs.liveWidgetConfig,
                  )..['reduceMotion'] = !v;
                  controller.savePreferences(
                    prefs.copyWith(liveWidgetConfig: nextConfig),
                  );
                },
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Body diagram / Exercise drawings',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        segments: const <ButtonSegment<String>>[
                          ButtonSegment<String>(
                            value: 'male',
                            label: Text('Male'),
                          ),
                          ButtonSegment<String>(
                            value: 'female',
                            label: Text('Female'),
                          ),
                        ],
                        selected: <String>{diagramSex},
                        onSelectionChanged: (sel) {
                          final nextConfig = Map<String, dynamic>.from(
                            prefs.liveWidgetConfig,
                          )..['bodyDiagramSex'] = sel.first;
                          controller.savePreferences(
                            prefs.copyWith(liveWidgetConfig: nextConfig),
                          );
                        },
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  'On Home',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
              for (final entry in _homeCardLabels.entries)
                SwitchListTile(
                  title: Text(entry.value),
                  value: (homeCardStates[entry.key] ?? 'shown') != 'hidden',
                  onChanged: (v) => _setHomeCard(prefs, entry.key, v),
                ),
            ],
          ),
        );
      },
    );
  }
}
