import 'package:flutter/material.dart';

import '../../models/server_connection.dart';
import '../../state/open_gym_controller.dart';

/// Look & Home settings: streak freezes, sick & travel weeks, motion,
/// body diagram / exercise drawings sex, and Home tab card toggles.
class LookHomeSettingsPage extends StatelessWidget {
  const LookHomeSettingsPage({super.key, required this.controller});

  final OpenGymController controller;

  static const Map<String, String> _homeCardLabels = <String, String>{
    'todayWorkout': "Today's workout card",
    'weeklyMuscles': 'Weekly muscle volume summary',
    'streakCard': 'Streak & consistency card',
    'bodyWeight': 'Body weight trend card',
    'quickTools': 'Quick tools shortcut',
  };

  Map<String, bool> _homeCards(OpenGymPreferences prefs) {
    final raw = prefs.liveWidgetConfig['homeCards'];
    final result = <String, bool>{for (final k in _homeCardLabels.keys) k: true};
    if (raw is Map) {
      for (final entry in raw.entries) {
        if (entry.value is bool) {
          result[entry.key.toString()] = entry.value as bool;
        }
      }
    }
    return result;
  }

  Future<void> _setHomeCard(
    OpenGymPreferences prefs,
    String key,
    bool value,
  ) async {
    final nextCards = _homeCards(prefs)..[key] = value;
    final nextConfig = Map<String, dynamic>.from(prefs.liveWidgetConfig)
      ..['homeCards'] = nextCards;
    await controller.savePreferences(
      prefs.copyWith(liveWidgetConfig: nextConfig),
    );
  }

  String _isoWeekKey(DateTime date) {
    final thursday = date.add(Duration(days: 4 - date.weekday));
    final firstJan = DateTime(thursday.year, 1, 1);
    final week = ((thursday.difference(firstJan).inDays) / 7).floor() + 1;
    return '${thursday.year}-W${week.toString().padLeft(2, '0')}';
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
        final sickCount = const <int>[0, 2, 4, 6].contains(
          prefs.sickTravelWeeks.length,
        )
            ? prefs.sickTravelWeeks.length
            : (prefs.sickTravelWeeks.isEmpty ? 0 : 2);
        final homeCards = _homeCards(prefs);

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
                    final wk = _isoWeekKey(DateTime.now());
                    if (prefs.streakFreezes.contains(wk)) {
                      final next = List<String>.from(prefs.streakFreezes)
                        ..remove(wk);
                      controller.savePreferences(
                        prefs.copyWith(streakFreezes: next),
                      );
                    } else {
                      final next = <String>[...prefs.streakFreezes, wk];
                      controller.savePreferences(
                        prefs.copyWith(streakFreezes: next),
                      );
                    }
                  },
                  child: Text(
                    prefs.streakFreezes.contains(_isoWeekKey(DateTime.now()))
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
                            (i) => _isoWeekKey(now.add(Duration(days: i * 7))),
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
                  value: homeCards[entry.key] ?? true,
                  onChanged: (v) => _setHomeCard(prefs, entry.key, v),
                ),
            ],
          ),
        );
      },
    );
  }
}
