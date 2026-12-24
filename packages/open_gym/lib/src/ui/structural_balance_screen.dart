import 'package:flutter/material.dart';

import '../state/analytics_service.dart';
import '../state/open_gym_controller.dart';
import '../state/personal_record_service.dart';

/// Structural Balance ratios screen (`#/structural-balance`) supporting
/// `Poliquin`, `Thibaudeau (Powerlifting)`, and `ATG` presets anchored to
/// Close-Grip Bench & High-Bar Back Squat, with weakest-link detection and
/// `Change exercise` pickers.
class StructuralBalanceScreen extends StatefulWidget {
  const StructuralBalanceScreen({super.key, required this.controller});

  static const String routeName = '#/structural-balance';

  final OpenGymController controller;

  @override
  State<StructuralBalanceScreen> createState() =>
      _StructuralBalanceScreenState();
}

class _StructuralBalanceScreenState extends State<StructuralBalanceScreen> {
  StructuralBalanceSystem _system = StructuralBalanceSystem.poliquin;
  String? _squatAnchorOverride;
  String? _closeGripAnchorOverride;
  final Map<String, String> _liftExerciseOverrides = <String, String>{};

  Map<String, double> _best1RmByExerciseName() {
    final formula = widget.controller.preferences.oneRmFormula;
    final best = <String, double>{};
    for (final log in widget.controller.history) {
      for (final entry in log.entries) {
        final key = entry.exerciseName.toLowerCase();
        for (final set in entry.sets) {
          if (!set.isCompleted || set.isWarmup) continue;
          final e1rm = OneRmEstimator.estimate(
            set.weight,
            set.totalReps,
            formula: formula,
          );
          if (e1rm != null && e1rm > (best[key] ?? 0)) {
            best[key] = e1rm;
          }
        }
      }
    }
    return best;
  }

  ({String name, double? oneRm}) _resolveExercise(
    Map<String, double> bestByName,
    String? overrideName,
    List<String> keywords,
    String fallbackName,
  ) {
    if (overrideName != null) {
      return (
        name: overrideName,
        oneRm: bestByName[overrideName.toLowerCase()],
      );
    }
    String? matchedName;
    double? best;
    for (final entry in bestByName.entries) {
      if (keywords.any((kw) => entry.key.contains(kw))) {
        if (best == null || entry.value > best) {
          best = entry.value;
          matchedName = entry.key;
        }
      }
    }
    if (matchedName != null) {
      // Recover original casing from history/exercises if possible
      final exMatch = widget.controller.exercises
          .where((e) => e.name.toLowerCase() == matchedName)
          .firstOrNull;
      return (name: exMatch?.name ?? fallbackName, oneRm: best);
    }
    return (name: fallbackName, oneRm: null);
  }

  Future<String?> _pickExercise(BuildContext context, String current) async {
    final names = <String>{
      ...widget.controller.exercises.map((e) => e.name),
      for (final log in widget.controller.history)
        for (final e in log.entries) e.exerciseName,
    }.toList()..sort();

    String query = '';
    return showDialog<String>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final filtered = query.isEmpty
              ? names
              : names
                    .where((n) => n.toLowerCase().contains(query.toLowerCase()))
                    .toList();
          return AlertDialog(
            title: const Text('Change exercise'),
            content: SizedBox(
              width: double.maxFinite,
              height: 360,
              child: Column(
                children: <Widget>[
                  TextField(
                    decoration: const InputDecoration(
                      prefixIcon: Icon(Icons.search),
                      hintText: 'Search exercises...',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    onChanged: (v) => setDialogState(() => query = v),
                  ),
                  const SizedBox(height: 8),
                  Expanded(
                    child: filtered.isEmpty
                        ? const Center(child: Text('No matching exercises'))
                        : ListView.builder(
                            itemCount: filtered.length,
                            itemBuilder: (_, i) {
                              final name = filtered[i];
                              return ListTile(
                                dense: true,
                                title: Text(name),
                                selected: name == current,
                                onTap: () => Navigator.of(dialogCtx).pop(name),
                              );
                            },
                          ),
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(),
                child: const Text('Cancel'),
              ),
            ],
          );
        },
      ),
    );
  }

  List<({String label, double ratio, List<String> keywords})> _specsFor(
    StructuralBalanceSystem system,
  ) {
    switch (system) {
      case StructuralBalanceSystem.poliquin:
        return const <({String label, double ratio, List<String> keywords})>[
          (
            label: 'High-Bar Back Squat',
            ratio: 1.0,
            keywords: <String>['high-bar', 'back squat', 'barbell squat'],
          ),
          (
            label: 'Close-Grip Bench Press',
            ratio: 0.70,
            keywords: <String>['close-grip', 'close grip', 'bench press'],
          ),
          (
            label: 'Front Squat',
            ratio: 0.85,
            keywords: <String>['front squat'],
          ),
          (
            label: 'Incline Bench Press',
            ratio: 0.63,
            keywords: <String>['incline'],
          ),
          (
            label: 'Overhead Press',
            ratio: 0.45,
            keywords: <String>['overhead press', 'military press'],
          ),
          (
            label: 'Barbell Row',
            ratio: 0.60,
            keywords: <String>['bent-over row', 'barbell row'],
          ),
          (
            label: 'Barbell Curl',
            ratio: 0.33,
            keywords: <String>['barbell curl'],
          ),
        ];
      case StructuralBalanceSystem.thibaudeau:
        return const <({String label, double ratio, List<String> keywords})>[
          (
            label: 'High-Bar Back Squat',
            ratio: 1.0,
            keywords: <String>['high-bar', 'back squat', 'barbell squat'],
          ),
          (
            label: 'Close-Grip Bench Press',
            ratio: 0.70,
            keywords: <String>['close-grip', 'close grip', 'bench press'],
          ),
          (
            label: 'Front Squat',
            ratio: 0.85,
            keywords: <String>['front squat'],
          ),
          (
            label: 'Deadlift',
            ratio: 1.20,
            keywords: <String>['barbell deadlift', 'deadlift'],
          ),
          (
            label: 'Overhead Press',
            ratio: 0.50,
            keywords: <String>['overhead press'],
          ),
          (
            label: 'Barbell Row',
            ratio: 0.68,
            keywords: <String>['bent-over row', 'barbell row'],
          ),
        ];
      case StructuralBalanceSystem.atg:
        return const <({String label, double ratio, List<String> keywords})>[
          (
            label: 'High-Bar Back Squat',
            ratio: 1.0,
            keywords: <String>['high-bar', 'back squat', 'barbell squat'],
          ),
          (
            label: 'Close-Grip Bench Press',
            ratio: 0.65,
            keywords: <String>['close-grip', 'close grip', 'bench press'],
          ),
          (
            label: 'ATG Split Squat',
            ratio: 0.50,
            keywords: <String>['split squat', 'lunge'],
          ),
          (
            label: 'Romanian Deadlift',
            ratio: 0.75,
            keywords: <String>['romanian deadlift', 'leg curl'],
          ),
          (
            label: 'Incline Dumbbell Press',
            ratio: 0.55,
            keywords: <String>['incline'],
          ),
          (
            label: 'Pull-Up',
            ratio: 0.65,
            keywords: <String>['pull-up', 'chin-up'],
          ),
        ];
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final unit = widget.controller.preferences.weightUnit;
        final bestByName = _best1RmByExerciseName();

        final squatAnchor = _resolveExercise(
          bestByName,
          _squatAnchorOverride,
          const <String>['high-bar', 'back squat', 'barbell squat', 'squat'],
          'High-Bar Back Squat',
        );
        final closeGripAnchor = _resolveExercise(
          bestByName,
          _closeGripAnchorOverride,
          const <String>['close-grip', 'close grip', 'bench press'],
          'Close-Grip Bench Press',
        );

        final anchor1Rm =
            squatAnchor.oneRm ??
            (closeGripAnchor.oneRm != null
                ? closeGripAnchor.oneRm! / 0.70
                : 0.0);

        final specs = _specsFor(_system);
        final items = specs.map((spec) {
          final resolved = _resolveExercise(
            bestByName,
            _liftExerciseOverrides[spec.label],
            spec.keywords,
            spec.label,
          );
          final target1Rm = anchor1Rm > 0 ? anchor1Rm * spec.ratio : 0.0;
          final actual = resolved.oneRm;
          final actualRatio = (actual != null && anchor1Rm > 0)
              ? actual / anchor1Rm
              : null;
          String status = 'untested';
          if (actual != null && target1Rm > 0) {
            final diff = actual / target1Rm;
            if (diff < 0.90) {
              status = 'lagging';
            } else if (diff > 1.10) {
              status = 'dominant';
            } else {
              status = 'balanced';
            }
          }
          return (
            label: spec.label,
            exerciseName: resolved.name,
            targetRatio: spec.ratio,
            target1Rm: target1Rm,
            actual1Rm: actual,
            actualRatio: actualRatio,
            status: status,
          );
        }).toList();

        // Find weakest link among tested lifts
        final tested = items
            .where((i) => i.actual1Rm != null && i.target1Rm > 0)
            .toList();
        tested.sort(
          (a, b) =>
              (a.actual1Rm! / a.target1Rm).compareTo(b.actual1Rm! / b.target1Rm),
        );
        final weakest = tested.isNotEmpty && (tested.first.actual1Rm! / tested.first.target1Rm) < 0.95
            ? tested.first
            : null;

        return Scaffold(
          appBar: AppBar(title: const Text('Structural balance')),
          body: ListView(
            padding: const EdgeInsets.all(16),
            children: <Widget>[
              SegmentedButton<StructuralBalanceSystem>(
                segments: const <ButtonSegment<StructuralBalanceSystem>>[
                  ButtonSegment<StructuralBalanceSystem>(
                    value: StructuralBalanceSystem.poliquin,
                    label: Text('Poliquin'),
                  ),
                  ButtonSegment<StructuralBalanceSystem>(
                    value: StructuralBalanceSystem.thibaudeau,
                    label: Text('Thibaudeau'),
                  ),
                  ButtonSegment<StructuralBalanceSystem>(
                    value: StructuralBalanceSystem.atg,
                    label: Text('ATG'),
                  ),
                ],
                selected: <StructuralBalanceSystem>{_system},
                onSelectionChanged: (s) => setState(() => _system = s.first),
              ),
              const SizedBox(height: 6),
              Text(
                switch (_system) {
                  StructuralBalanceSystem.poliquin =>
                    'Poliquin Structural Balance ratios',
                  StructuralBalanceSystem.thibaudeau =>
                    'Thibaudeau (Powerlifting) ratios',
                  StructuralBalanceSystem.atg =>
                    'ATG (Athletic Truth Group) ratios',
                },
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _AnchorCard(
                      title: 'Lower Anchor',
                      exerciseName: squatAnchor.name,
                      oneRm: squatAnchor.oneRm,
                      unit: unit,
                      onChangeExercise: () async {
                        final picked = await _pickExercise(
                          context,
                          squatAnchor.name,
                        );
                        if (picked != null) {
                          setState(() => _squatAnchorOverride = picked);
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _AnchorCard(
                      title: 'Upper Anchor',
                      exerciseName: closeGripAnchor.name,
                      oneRm: closeGripAnchor.oneRm,
                      unit: unit,
                      onChangeExercise: () async {
                        final picked = await _pickExercise(
                          context,
                          closeGripAnchor.name,
                        );
                        if (picked != null) {
                          setState(() => _closeGripAnchorOverride = picked);
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (weakest != null)
                Card(
                  color: colorScheme.errorContainer,
                  child: ListTile(
                    leading: Icon(
                      Icons.warning_amber_rounded,
                      color: colorScheme.onErrorContainer,
                    ),
                    title: Text(
                      'Weakest link: ${weakest.label}',
                      style: TextStyle(
                        color: colorScheme.onErrorContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    subtitle: Text(
                      'Est. ${weakest.actual1Rm!.toStringAsFixed(1)} $unit vs '
                      'target ${weakest.target1Rm.toStringAsFixed(1)} $unit '
                      '(${(weakest.actual1Rm! / weakest.target1Rm * 100).round()}%)',
                      style: TextStyle(color: colorScheme.onErrorContainer),
                    ),
                  ),
                ),
              if (anchor1Rm <= 0)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(16),
                    child: Text(
                      'Log High-Bar Back Squat or Close-Grip Bench Press sets to compute your structural balance targets.',
                    ),
                  ),
                )
              else
                ...items.map((item) {
                  final progress = (item.actual1Rm != null && item.target1Rm > 0)
                      ? (item.actual1Rm! / item.target1Rm).clamp(0.0, 1.3)
                      : 0.0;
                  final statusColor = switch (item.status) {
                    'balanced' => Colors.green,
                    'lagging' => colorScheme.error,
                    'dominant' => colorScheme.tertiary,
                    _ => colorScheme.onSurfaceVariant,
                  };
                  return Card(
                    margin: const EdgeInsets.only(bottom: 10),
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            children: <Widget>[
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: <Widget>[
                                    Text(
                                      item.label,
                                      style: theme.textTheme.titleSmall
                                          ?.copyWith(
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    if (item.exerciseName != item.label)
                                      Text(
                                        'Mapped: ${item.exerciseName}',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                            ),
                                      ),
                                  ],
                                ),
                              ),
                              Chip(
                                visualDensity: VisualDensity.compact,
                                label: Text(
                                  item.status.toUpperCase(),
                                  style: TextStyle(
                                    fontSize: 10,
                                    fontWeight: FontWeight.w700,
                                    color: statusColor,
                                  ),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: <Widget>[
                              Text(
                                'Target ${(item.targetRatio * 100).round()}% • '
                                '${item.target1Rm.toStringAsFixed(1)} $unit',
                                style: theme.textTheme.bodySmall,
                              ),
                              Text(
                                item.actual1Rm != null
                                    ? 'Actual: ${item.actual1Rm!.toStringAsFixed(1)} $unit '
                                          '(${(item.actualRatio! * 100).round()}%)'
                                    : 'Untested',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 6),
                          LinearProgressIndicator(
                            value: (progress / 1.0).clamp(0.0, 1.0),
                            color: statusColor,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          const SizedBox(height: 4),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              onPressed: () async {
                                final picked = await _pickExercise(
                                  context,
                                  item.exerciseName,
                                );
                                if (picked != null) {
                                  setState(() {
                                    _liftExerciseOverrides[item.label] = picked;
                                  });
                                }
                              },
                              child: const Text('Change exercise'),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        );
      },
    );
  }
}

class _AnchorCard extends StatelessWidget {
  const _AnchorCard({
    required this.title,
    required this.exerciseName,
    required this.oneRm,
    required this.unit,
    required this.onChangeExercise,
  });

  final String title;
  final String exerciseName;
  final double? oneRm;
  final String unit;
  final VoidCallback onChangeExercise;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              title,
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 2),
            Text(
              exerciseName,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              oneRm != null
                  ? '${oneRm!.toStringAsFixed(1)} $unit 1RM'
                  : 'No 1RM yet',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.primary,
                fontWeight: FontWeight.w600,
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(
                padding: EdgeInsets.zero,
                visualDensity: VisualDensity.compact,
              ),
              onPressed: onChangeExercise,
              child: const Text('Change exercise'),
            ),
          ],
        ),
      ),
    );
  }
}
