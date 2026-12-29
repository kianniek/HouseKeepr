import 'package:flutter/material.dart';
import 'package:health_keepr/health_keepr.dart';

import '../../models/server_connection.dart';
import '../../state/open_gym_controller.dart';

/// Live widget settings: interactive preview (Lock Screen | Notification;
/// Strength set | Resting | All done), Clean | Detailed style, field
/// visibility switches, and Android Live Update system settings link.
class LiveWidgetSettingsPage extends StatefulWidget {
  const LiveWidgetSettingsPage({super.key, required this.controller});

  final OpenGymController controller;

  @override
  State<LiveWidgetSettingsPage> createState() => _LiveWidgetSettingsPageState();
}

class _LiveWidgetSettingsPageState extends State<LiveWidgetSettingsPage> {
  String _surface = 'lock_screen';
  String _previewState = 'strength_set';

  static const Map<String, String> _fieldLabels = <String, String>{
    'showExercise': 'Show exercise name',
    'showSetTarget': 'Show set & weight/reps',
    'showRestTimer': 'Show rest countdown',
    'showNextSet': 'Show next set preview',
    'showElapsed': 'Show workout elapsed time',
    'showProgress': 'Show progress bar',
  };

  bool _fieldEnabled(OpenGymPreferences prefs, String key) {
    final raw = prefs.liveWidgetConfig[key];
    return raw is bool ? raw : true;
  }

  Future<void> _setConfig(
    OpenGymPreferences prefs,
    String key,
    dynamic value,
  ) async {
    final next = Map<String, dynamic>.from(prefs.liveWidgetConfig)
      ..[key] = value;
    await widget.controller.savePreferences(
      prefs.copyWith(liveWidgetConfig: next),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final prefs = widget.controller.preferences;
        final style = (prefs.liveWidgetConfig['style'] as String?) == 'clean'
            ? 'clean'
            : 'detailed';
        final status = widget.controller.liveUpdateStatus;

        return Scaffold(
          appBar: AppBar(title: const Text('Live widget')),
          body: ListView(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: SegmentedButton<String>(
                  segments: const <ButtonSegment<String>>[
                    ButtonSegment<String>(
                      value: 'lock_screen',
                      label: Text('Lock Screen'),
                    ),
                    ButtonSegment<String>(
                      value: 'notification',
                      label: Text('Notification'),
                    ),
                  ],
                  selected: <String>{_surface},
                  onSelectionChanged: (sel) =>
                      setState(() => _surface = sel.first),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                child: SegmentedButton<String>(
                  segments: const <ButtonSegment<String>>[
                    ButtonSegment<String>(
                      value: 'strength_set',
                      label: Text('Strength set'),
                    ),
                    ButtonSegment<String>(
                      value: 'resting',
                      label: Text('Resting'),
                    ),
                    ButtonSegment<String>(
                      value: 'all_done',
                      label: Text('All done'),
                    ),
                  ],
                  selected: <String>{_previewState},
                  onSelectionChanged: (sel) =>
                      setState(() => _previewState = sel.first),
                ),
              ),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 16),
                child: _LiveWidgetPreviewCard(
                  surface: _surface,
                  previewState: _previewState,
                  detailed: style == 'detailed',
                  showExercise: _fieldEnabled(prefs, 'showExercise'),
                  showSetTarget: _fieldEnabled(prefs, 'showSetTarget'),
                  showRestTimer: _fieldEnabled(prefs, 'showRestTimer'),
                  showNextSet: _fieldEnabled(prefs, 'showNextSet'),
                  showElapsed: _fieldEnabled(prefs, 'showElapsed'),
                  showProgress: _fieldEnabled(prefs, 'showProgress'),
                  unit: prefs.weightUnit,
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Widget density',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        segments: const <ButtonSegment<String>>[
                          ButtonSegment<String>(
                            value: 'clean',
                            label: Text('Clean'),
                          ),
                          ButtonSegment<String>(
                            value: 'detailed',
                            label: Text('Detailed'),
                          ),
                        ],
                        selected: <String>{style},
                        onSelectionChanged: (sel) =>
                            _setConfig(prefs, 'style', sel.first),
                      ),
                    ),
                  ],
                ),
              ),
              const Divider(),
              for (final entry in _fieldLabels.entries)
                SwitchListTile(
                  title: Text(entry.value),
                  value: _fieldEnabled(prefs, entry.key),
                  onChanged: (v) => _setConfig(prefs, entry.key, v),
                ),
              if (status.isSupported) ...<Widget>[
                const Divider(),
                ListTile(
                  leading: Icon(
                    status.canPostPromotedNotifications
                        ? Icons.notifications_active_rounded
                        : Icons.notifications_active_outlined,
                  ),
                  title: const Text('Android Live Update settings'),
                  subtitle: Text(
                    status.canPostPromotedNotifications
                        ? 'Promoted live notifications are enabled'
                        : 'Open system settings to allow Live Updates',
                  ),
                  trailing: const Icon(Icons.open_in_new),
                  onTap: () => widget.controller.openLiveUpdateSettings(),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}

class _LiveWidgetPreviewCard extends StatelessWidget {
  const _LiveWidgetPreviewCard({
    required this.surface,
    required this.previewState,
    required this.detailed,
    required this.showExercise,
    required this.showSetTarget,
    required this.showRestTimer,
    required this.showNextSet,
    required this.showElapsed,
    required this.showProgress,
    required this.unit,
  });

  final String surface;
  final String previewState;
  final bool detailed;
  final bool showExercise;
  final bool showSetTarget;
  final bool showRestTimer;
  final bool showNextSet;
  final bool showElapsed;
  final bool showProgress;
  final String unit;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cs = theme.colorScheme;
    final isLock = surface == 'lock_screen';

    final title = switch (previewState) {
      'resting' => 'Resting • 01:12',
      'all_done' => 'Workout Complete!',
      _ => 'Push Day',
    };

    return Card(
      elevation: isLock ? 0 : 2,
      color: isLock ? cs.surfaceContainerHighest : cs.surfaceContainerLow,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(isLock ? 20 : 14),
        side: BorderSide(color: cs.outlineVariant),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(Icons.fitness_center, size: 18, color: cs.primary),
                const SizedBox(width: 8),
                Text(
                  '${OpenGymStrings.moduleName} • $title',
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: cs.primary,
                  ),
                ),
                const Spacer(),
                if (showElapsed)
                  Text('32:14', style: theme.textTheme.labelMedium),
              ],
            ),
            const SizedBox(height: 8),
            if (previewState == 'all_done')
              Text(
                '14 / 14 sets completed • Great session!',
                style: theme.textTheme.bodyMedium,
              )
            else ...<Widget>[
              if (showExercise)
                Text('Barbell Bench Press', style: theme.textTheme.titleMedium),
              if (showSetTarget)
                Text(
                  'Set 3 of 4 • 80 $unit × 8 reps',
                  style: theme.textTheme.bodyMedium,
                ),
              if (detailed && previewState == 'resting' && showRestTimer)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Rest remaining: 72s  (+15s | Skip)',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.primary,
                    ),
                  ),
                ),
              if (detailed && showNextSet)
                Padding(
                  padding: const EdgeInsets.only(top: 4),
                  child: Text(
                    'Next: Dumbbell Incline Press • 28 $unit × 10',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: cs.onSurfaceVariant,
                    ),
                  ),
                ),
            ],
            if (showProgress) ...<Widget>[
              const SizedBox(height: 10),
              LinearProgressIndicator(
                value: previewState == 'all_done' ? 1.0 : 0.64,
                borderRadius: BorderRadius.circular(4),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
