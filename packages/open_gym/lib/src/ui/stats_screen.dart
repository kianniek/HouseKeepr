import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../models/exercise.dart';
import '../models/server_connection.dart';
import '../models/weigh_in.dart';
import '../models/workout_log.dart';
import '../state/analytics_service.dart';
import '../state/open_gym_controller.dart';
import '../state/personal_record_service.dart';
import 'measurements_screen.dart';
import 'progress_photos_screen.dart';
import 'structural_balance_screen.dart';
import 'tools_screen.dart';
import 'widgets/activity_heatmap_widget.dart';
import 'widgets/body_map_widget.dart';
import 'widgets/line_chart_widget.dart';
import 'widgets/performance_report_pdf.dart';
import 'workout_history_screen.dart';

/// Stats screen matching `stats_overview.png`, `stats_body.png`,
/// `stats_lifts.png`, and `stats_effort.png` with Material 3 components.
class StatsScreen extends StatefulWidget {
  const StatsScreen({
    super.key,
    required this.controller,
    this.embedded = false,
  });

  final OpenGymController controller;
  final bool embedded;

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

enum _StatsTab { overview, body, lifts, effort }

enum _LiftChartMetric { topSet, est1rm, volume }

enum _DateRangeFilter { m1, m3, y1, all }

enum _EffortRangeFilter { d30, d90, y1, all }

enum _MuscleMapMode { sets, fatigue, strength }

class _StatsScreenState extends State<StatsScreen> {
  _StatsTab _tab = _StatsTab.overview;
  bool _heatmapVolume = false;
  String? _selectedLiftId;
  _LiftChartMetric _liftMetric = _LiftChartMetric.topSet;
  _DateRangeFilter _liftRange = _DateRangeFilter.m3;
  _EffortRangeFilter _effortRange = _EffortRangeFilter.d90;
  _MuscleMapMode _muscleMapMode = _MuscleMapMode.sets;
  bool _muscleSetsPlanned = false;
  int _muscleWeekOffset = 0;
  String? _selectedMuscleKey;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final history = widget.controller.history;
        final unit = widget.controller.preferences.weightUnit;

        final bodyContent = ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Stats',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      Text(
                        'Progress & history',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: 'Performance report (PDF)',
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  onPressed: () => PerformanceReportPdf.showRangeDialog(
                    context,
                    widget.controller,
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  tooltip: 'Gym Tools',
                  icon: const Icon(Icons.calculate_outlined),
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) =>
                          ToolsScreen(controller: widget.controller),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                IconButton.filledTonal(
                  tooltip: 'Workout History',
                  icon: const Icon(Icons.history),
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('History')),
                        body: WorkoutHistoryScreen(
                          controller: widget.controller,
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            SegmentedButton<_StatsTab>(
              showSelectedIcon: false,
              segments: const <ButtonSegment<_StatsTab>>[
                ButtonSegment<_StatsTab>(
                  value: _StatsTab.overview,
                  label: Text(
                    'Overview',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ButtonSegment<_StatsTab>(
                  value: _StatsTab.body,
                  label: Text(
                    'Body',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ButtonSegment<_StatsTab>(
                  value: _StatsTab.lifts,
                  label: Text(
                    'Lifts',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                ButtonSegment<_StatsTab>(
                  value: _StatsTab.effort,
                  label: Text(
                    'Effort',
                    maxLines: 1,
                    softWrap: false,
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
              ],
              selected: <_StatsTab>{_tab},
              onSelectionChanged: (s) => setState(() => _tab = s.first),
            ),
            const SizedBox(height: 16),
            if (_tab == _StatsTab.overview)
              ..._buildOverview(context, history, unit),
            if (_tab == _StatsTab.body) ..._buildBody(context, unit),
            if (_tab == _StatsTab.lifts) ..._buildLifts(context, history, unit),
            if (_tab == _StatsTab.effort) ..._buildEffort(context, history),
          ],
        );

        if (widget.embedded) {
          return bodyContent;
        }
        return Scaffold(
          appBar: AppBar(title: const Text('Stats')),
          body: bodyContent,
        );
      },
    );
  }

  // ── Overview Tab ─────────────────────────────────────────────────────────

  List<Widget> _buildOverview(
    BuildContext context,
    List<WorkoutLog> history,
    String unit,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final prefs = widget.controller.preferences;
    final now = DateTime.now();
    final thisMonthCount = history.where((w) {
      final dt = DateTime.tryParse(w.startedAt)?.toLocal();
      return dt != null && dt.year == now.year && dt.month == now.month;
    }).length;
    final totalSets = history.fold<int>(
      0,
      (sum, w) => sum + w.completedSetsCount,
    );
    final totalHours =
        (history.fold<int>(0, (s, w) => s + w.durationSeconds) / 3600.0);
    final lifetimeVol = widget.controller.totalLifetimeVolume;
    final formattedLifetime = lifetimeVol >= 1000
        ? '${(lifetimeVol / 1000).toStringAsFixed(1)} t'
        : '${lifetimeVol.toStringAsFixed(0)} $unit';
    final lifetimeWeightFun = lifetimeVol >= 75000
        ? 'About the weight of a space shuttle orbiter'
        : lifetimeVol >= 15000
        ? 'About the weight of a school bus'
        : lifetimeVol >= 5000
        ? 'About the weight of an adult elephant'
        : lifetimeVol >= 500
        ? 'About the weight of a grand piano'
        : 'Every rep adds up';

    final cutoff30 = now.subtract(const Duration(days: 30));
    final weighIns = widget.controller.weighIns;
    String weight30dText = '—';
    if (weighIns.length >= 2) {
      final latestW = weighIns.first.weightKg;
      final older =
          weighIns.where((w) {
            final dt = DateTime.tryParse(w.date);
            return dt != null && !dt.isAfter(cutoff30);
          }).firstOrNull ??
          weighIns.last;
      final diff = latestW - older.weightKg;
      final sign = diff > 0 ? '+' : '';
      weight30dText = '$sign${diff.toStringAsFixed(1)} $unit';
    }
    final streak = widget.controller.weeklyStreak;
    final currentWeekKey = OpenGymAnalyticsService.weekKeyFor(
      now,
      weekStartsOn: prefs.weekStartsOn,
    );
    final isCurrentWeekFrozen = prefs.streakFreezes.contains(currentWeekKey);

    // XP & Level calculation (100 XP per workout + 10 XP per completed set)
    final totalXp = history.length * 100 + totalSets * 10;
    const xpPerLevel = 500;
    final level = (totalXp ~/ xpPerLevel) + 1;
    final levelXp = totalXp % xpPerLevel;
    final levelProgress = levelXp / xpPerLevel;

    return <Widget>[
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: _MiniStat(
                      label: 'Workouts',
                      value: '${history.length}',
                    ),
                  ),
                  Expanded(
                    child: _MiniStat(
                      label: 'This month',
                      value: '$thisMonthCount',
                    ),
                  ),
                  Expanded(
                    child: _MiniStat(label: 'Weight 30d', value: weight30dText),
                  ),
                ],
              ),
              const Divider(height: 24),
              Text(
                'Lifted in total',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                formattedLifetime,
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              Text(
                '${history.length} workouts • $totalSets sets • ${totalHours.toStringAsFixed(1)} h',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                lifetimeWeightFun,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      // Level / XP card
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    'Level $level',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    '$totalXp XP ($levelXp / $xpPerLevel)',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: levelProgress,
                borderRadius: BorderRadius.circular(4),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      // Streak, Streak Freezes & How streaks work
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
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
                          '${streak.currentWeeks} week streak',
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'Best ${streak.longestWeeks} weeks • '
                          '${prefs.streakFreezes.length} streak freezes',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  TextButton(
                    onPressed: () => _showHowStreaksWorkSheet(context),
                    child: const Text('How streaks work'),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: <int>[2, 4, 8, 12, 26, 52].map((w) {
                  final reached = streak.longestWeeks >= w;
                  return Chip(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: reached
                        ? colorScheme.primaryContainer
                        : null,
                    label: Text(
                      '${w}w',
                      style: TextStyle(
                        color: reached ? colorScheme.onPrimaryContainer : null,
                        fontWeight: reached ? FontWeight.w700 : null,
                      ),
                    ),
                  );
                }).toList(),
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  OutlinedButton.icon(
                    icon: Icon(
                      isCurrentWeekFrozen
                          ? Icons.ac_unit
                          : Icons.shield_outlined,
                      size: 18,
                    ),
                    label: Text(
                      isCurrentWeekFrozen ? 'Week frozen' : 'Freeze this week',
                    ),
                    onPressed: () async {
                      final next = List<String>.from(prefs.streakFreezes);
                      if (isCurrentWeekFrozen) {
                        next.remove(currentWeekKey);
                      } else {
                        next.add(currentWeekKey);
                      }
                      await widget.controller.savePreferences(
                        prefs.copyWith(streakFreezes: next),
                      );
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      ActivityHeatmapWidget(
        history: history,
        byVolume: _heatmapVolume,
        weekStartsOn: prefs.weekStartsOn,
        onToggleVolume: (v) => setState(() => _heatmapVolume = v),
      ),
      const SizedBox(height: 16),
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text('Recent workouts', style: theme.textTheme.titleMedium),
          TextButton(
            onPressed: () => Navigator.of(context).push<void>(
              MaterialPageRoute<void>(
                builder: (_) => Scaffold(
                  appBar: AppBar(title: const Text('History')),
                  body: WorkoutHistoryScreen(controller: widget.controller),
                ),
              ),
            ),
            child: Text('All ${history.length} >'),
          ),
        ],
      ),
      if (history.isEmpty)
        const Card(
          child: Padding(
            padding: EdgeInsets.all(16),
            child: Text('No workouts logged yet.'),
          ),
        )
      else
        ...history
            .take(3)
            .map(
              (w) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: CircleAvatar(
                    backgroundColor: colorScheme.primaryContainer,
                    foregroundColor: colorScheme.onPrimaryContainer,
                    child: const Icon(Icons.fitness_center, size: 18),
                  ),
                  title: Text(w.title),
                  subtitle: Text(
                    '${w.completedSetsCount} sets • ${w.totalVolume.toStringAsFixed(0)} $unit'
                    '${w.caloriesKcal != null ? ' • ${w.caloriesKcal!.round()} kcal' : ''}'
                    '${w.avgHeartRateBpm != null ? ' • ${w.avgHeartRateBpm} bpm' : ''}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                ),
              ),
            ),
      if (widget.controller.dailyHealthMetrics.isNotEmpty ||
          widget.controller.externalWorkouts.isNotEmpty) ...<Widget>[
        const SizedBox(height: 16),
        Text('Health Connect', style: theme.textTheme.titleMedium),
        const SizedBox(height: 8),
        _buildHealthConnectOverviewCard(context),
      ],
    ];
  }

  void _showHowStreaksWorkSheet(BuildContext context) {
    final prefs = widget.controller.preferences;
    const dayNames = <int, String>{
      1: 'Monday',
      2: 'Tuesday',
      3: 'Wednesday',
      4: 'Thursday',
      5: 'Friday',
      6: 'Saturday',
      7: 'Sunday',
    };
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => Padding(
        padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Text(
              'How streaks work',
              style: Theme.of(sheetCtx).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text(
              '• Complete at least 1 workout per week (starting on '
              '${dayNames[prefs.weekStartsOn] ?? 'Monday'}) to keep your streak alive.',
            ),
            const SizedBox(height: 8),
            const Text(
              '• Streak freezes and sick/travel weeks protect your streak when you need planned recovery without breaking your run.',
            ),
            const SizedBox(height: 8),
            const Text(
              '• Reach milestone badges at 2, 4, 8, 12, 26, and 52 weeks.',
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildHealthConnectOverviewCard(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final metrics = widget.controller.dailyHealthMetrics;
    final externals = widget.controller.externalWorkouts;

    final recent7 = metrics.take(7).toList();
    final activeKcal7d = recent7.fold<double>(
      0,
      (sum, d) => sum + d.activeCaloriesKcal,
    );
    final hrDays = recent7.where((d) => d.avgHeartRateBpm != null).toList();
    final avgHr = hrDays.isEmpty
        ? null
        : (hrDays.fold<int>(0, (s, d) => s + d.avgHeartRateBpm!) /
                  hrDays.length)
              .round();

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: _MiniStat(
                    label: 'Active kcal (7d)',
                    value: '${activeKcal7d.round()}',
                  ),
                ),
                Expanded(
                  child: _MiniStat(
                    label: 'Avg HR (7d)',
                    value: avgHr != null ? '$avgHr bpm' : '—',
                  ),
                ),
                Expanded(
                  child: _MiniStat(
                    label: 'External sessions',
                    value: '${externals.length}',
                  ),
                ),
              ],
            ),
            if (externals.isNotEmpty) ...<Widget>[
              const SizedBox(height: 12),
              const Divider(),
              ...externals
                  .take(3)
                  .map(
                    (ext) => ListTile(
                      contentPadding: EdgeInsets.zero,
                      dense: true,
                      leading: Icon(
                        Icons.directions_run_rounded,
                        color: colorScheme.secondary,
                      ),
                      title: Text(ext.title),
                      subtitle: Text(
                        '${(ext.durationSeconds / 60).round()} min'
                        '${ext.caloriesKcal != null ? ' • ${ext.caloriesKcal!.round()} kcal' : ''}'
                        '${ext.avgHeartRateBpm != null ? ' • ${ext.avgHeartRateBpm} bpm' : ''}',
                      ),
                    ),
                  ),
            ],
          ],
        ),
      ),
    );
  }

  // ── Body Tab ─────────────────────────────────────────────────────────────

  List<Widget> _buildBody(BuildContext context, String unit) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final weighIns = widget.controller.weighIns;
    final orderedWeighIns = weighIns.reversed.toList();
    final values = orderedWeighIns.map((w) => w.weightKg).toList();
    final dates = orderedWeighIns
        .map((w) => DateTime.tryParse(w.date) ?? DateTime.now())
        .toList();

    // Weekly rate trend readout
    String weeklyRateText = 'Log 2+ weigh-ins for weekly rate';
    if (orderedWeighIns.length >= 2) {
      final first = orderedWeighIns.first;
      final last = orderedWeighIns.last;
      final d1 = DateTime.tryParse(first.date);
      final d2 = DateTime.tryParse(last.date);
      if (d1 != null && d2 != null) {
        final days = math.max(1, d2.difference(d1).inDays);
        final ratePerWeek = ((last.weightKg - first.weightKg) / days) * 7.0;
        final sign = ratePerWeek > 0 ? '+' : '';
        weeklyRateText =
            'Weekly rate: $sign${ratePerWeek.toStringAsFixed(2)} $unit/wk';
      }
    }

    final measurements = widget.controller.measurements.reversed.toList();
    final measurementSeries =
        <({String label, List<double> values, String unit})>[
          (
            label: 'Body Fat %',
            values: measurements
                .map((m) => m.bodyFatPct)
                .whereType<double>()
                .toList(),
            unit: '%',
          ),
          (
            label: 'Waist',
            values: measurements
                .map((m) => m.waistCm)
                .whereType<double>()
                .toList(),
            unit: 'cm',
          ),
          (
            label: 'Chest',
            values: measurements
                .map((m) => m.chestCm)
                .whereType<double>()
                .toList(),
            unit: 'cm',
          ),
          (
            label: 'Arms',
            values: measurements
                .map((m) => m.armsCm)
                .whereType<double>()
                .toList(),
            unit: 'cm',
          ),
        ].where((s) => s.values.isNotEmpty).toList();

    return <Widget>[
      Text('Body', style: theme.textTheme.titleLarge),
      const SizedBox(height: 8),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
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
                          'Body weight ($unit)',
                          style: theme.textTheme.titleMedium,
                        ),
                        Text(
                          weeklyRateText,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Log'),
                    onPressed: () => _quickLogWeighIn(context),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              OpenGymLineChart(
                values: values,
                dates: dates,
                unit: unit,
                goalValue: widget.controller.preferences.goalWeightKg,
              ),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: () => Navigator.of(context).push<void>(
                    MaterialPageRoute<void>(
                      builder: (_) => Scaffold(
                        appBar: AppBar(title: const Text('Body & Weigh-ins')),
                        body: MeasurementsScreen(controller: widget.controller),
                      ),
                    ),
                  ),
                  child: const Text('All weigh-ins >'),
                ),
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Measurement sparklines',
                      style: theme.textTheme.titleMedium,
                    ),
                  ),
                  FilledButton.tonalIcon(
                    icon: const Icon(Icons.add, size: 16),
                    label: const Text('Log'),
                    onPressed: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) => Scaffold(
                          appBar: AppBar(
                            title: const Text('Body Measurements'),
                          ),
                          body: MeasurementsScreen(
                            controller: widget.controller,
                          ),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              if (measurementSeries.isEmpty)
                Text(
                  'Log body measurements to see trend sparklines.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                )
              else
                ...measurementSeries.map(
                  (s) => Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Text(s.label, style: theme.textTheme.labelMedium),
                            Text(
                              '${s.values.last.toStringAsFixed(1)} ${s.unit}',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        OpenGymLineChart(
                          values: s.values,
                          unit: s.unit,
                          height: 68,
                        ),
                      ],
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      Text('More', style: theme.textTheme.titleMedium),
      const SizedBox(height: 8),
      Card(
        child: Column(
          children: <Widget>[
            if (widget.controller.isModuleEnabled(
              'structural_balance',
            )) ...<Widget>[
              ListTile(
                leading: const Icon(Icons.balance_outlined),
                title: const Text('Structural balance'),
                subtitle: const Text('Poliquin, Thibaudeau & ATG lift ratios'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    settings: const RouteSettings(
                      name: StructuralBalanceScreen.routeName,
                    ),
                    builder: (_) =>
                        StructuralBalanceScreen(controller: widget.controller),
                  ),
                ),
              ),
              const Divider(height: 1),
            ],
            if (widget.controller.isModuleEnabled('measurements')) ...<Widget>[
              ListTile(
                title: const Text('Body measurements'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => Scaffold(
                      appBar: AppBar(title: const Text('Body Measurements')),
                      body: MeasurementsScreen(controller: widget.controller),
                    ),
                  ),
                ),
              ),
              const Divider(height: 1),
            ],
            if (widget.controller.isModuleEnabled(
              'progress_photos',
            )) ...<Widget>[
              ListTile(
                title: const Text('Progress photos'),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        ProgressPhotosScreen(controller: widget.controller),
                  ),
                ),
              ),
              const Divider(height: 1),
            ],
            ListTile(
              title: const Text('Tools & Calculators'),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => ToolsScreen(controller: widget.controller),
                ),
              ),
            ),
          ],
        ),
      ),
    ];
  }

  Future<void> _quickLogWeighIn(BuildContext context) async {
    final weightCtrl = TextEditingController();
    final saved = await showDialog<WeighIn>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Log Weigh-In'),
        content: TextField(
          controller: weightCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Weight (${widget.controller.preferences.weightUnit})',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final w = double.tryParse(weightCtrl.text.replaceAll(',', '.'));
              if (w == null || w <= 0) return;
              final weightKg = widget.controller.preferences.usePounds
                  ? w * 0.45359237
                  : w;
              final now = DateTime.now();
              final date =
                  '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
              Navigator.of(
                dialogCtx,
              ).pop(WeighIn.create(date: date, weightKg: weightKg));
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved != null) {
      await widget.controller.saveWeighIn(saved);
    }
  }

  // ── Lifts & Muscle Map Tab ───────────────────────────────────────────────

  DateTime? _liftRangeCutoff(DateTime now) {
    switch (_liftRange) {
      case _DateRangeFilter.m1:
        return now.subtract(const Duration(days: 30));
      case _DateRangeFilter.m3:
        return now.subtract(const Duration(days: 90));
      case _DateRangeFilter.y1:
        return now.subtract(const Duration(days: 365));
      case _DateRangeFilter.all:
        return null;
    }
  }

  List<Widget> _buildLifts(
    BuildContext context,
    List<WorkoutLog> history,
    String unit,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final prefs = widget.controller.preferences;
    final prs = widget.controller.allPersonalRecords;
    final activeId =
        _selectedLiftId ?? (prs.isNotEmpty ? prs.first.exerciseId : null);

    final now = DateTime.now();
    final cutoff = _liftRangeCutoff(now);

    final points = <double>[];
    final dates = <DateTime>[];
    final rirs = <int?>[];
    String activeName = 'Select an exercise';
    double? bestEst1Rm;

    if (activeId != null) {
      for (final log in history.reversed) {
        final dt = DateTime.tryParse(log.startedAt)?.toLocal();
        if (dt == null) continue;
        if (cutoff != null && dt.isBefore(cutoff)) continue;
        for (final entry in log.entries) {
          if (entry.exerciseId != activeId) continue;
          activeName = entry.exerciseName;
          final completed = entry.sets
              .where((s) => s.isCompleted && !s.isWarmup)
              .toList();
          if (completed.isEmpty) continue;

          double val = 0;
          int? pointRir;
          if (_liftMetric == _LiftChartMetric.topSet) {
            for (final s in completed) {
              if (s.weight >= val) {
                val = s.weight;
                pointRir =
                    s.rir ?? (s.rpe != null ? (10 - s.rpe!).round() : null);
              }
            }
          } else if (_liftMetric == _LiftChartMetric.est1rm) {
            for (final s in completed) {
              final e1rm =
                  OneRmEstimator.estimate(
                    s.weight,
                    s.totalReps,
                    formula: prefs.oneRmFormula,
                  ) ??
                  0;
              if (e1rm >= val) {
                val = e1rm;
                pointRir =
                    s.rir ?? (s.rpe != null ? (10 - s.rpe!).round() : null);
              }
            }
          } else {
            val = completed.fold<double>(0, (sum, s) => sum + s.volume);
          }

          for (final s in completed) {
            final e1rm = OneRmEstimator.estimate(
              s.weight,
              s.totalReps,
              formula: prefs.oneRmFormula,
            );
            if (e1rm != null && (bestEst1Rm == null || e1rm > bestEst1Rm)) {
              bestEst1Rm = e1rm;
            }
          }

          if (val > 0) {
            points.add(val);
            dates.add(dt);
            rirs.add(pointRir);
          }
        }
      }
    }

    // Strength level calculation
    final bw = widget.controller.weighIns.isNotEmpty
        ? widget.controller.weighIns.first.weightKg
        : null;
    final ratioToBw = (bestEst1Rm != null && bw != null && bw > 0)
        ? bestEst1Rm / bw
        : null;
    final strengthLevel = ratioToBw == null
        ? null
        : ratioToBw >= 1.75
        ? 'Elite'
        : ratioToBw >= 1.35
        ? 'Advanced'
        : ratioToBw >= 0.95
        ? 'Intermediate'
        : 'Novice';

    return <Widget>[
      Text('Lifts', style: theme.textTheme.titleLarge),
      const SizedBox(height: 8),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              if (prs.isNotEmpty)
                DropdownButtonFormField<String>(
                  initialValue: activeId,
                  decoration: const InputDecoration(
                    labelText: 'Exercise progress',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: prs
                      .map(
                        (p) => DropdownMenuItem<String>(
                          value: p.exerciseId,
                          child: Text(p.exerciseName),
                        ),
                      )
                      .toList(),
                  onChanged: (v) => setState(() => _selectedLiftId = v),
                )
              else
                Text(activeName, style: theme.textTheme.titleMedium),
              const SizedBox(height: 10),
              SegmentedButton<_LiftChartMetric>(
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const <ButtonSegment<_LiftChartMetric>>[
                  ButtonSegment<_LiftChartMetric>(
                    value: _LiftChartMetric.topSet,
                    label: Text('Top set'),
                  ),
                  ButtonSegment<_LiftChartMetric>(
                    value: _LiftChartMetric.est1rm,
                    label: Text('Est. 1RM'),
                  ),
                  ButtonSegment<_LiftChartMetric>(
                    value: _LiftChartMetric.volume,
                    label: Text('Volume'),
                  ),
                ],
                selected: <_LiftChartMetric>{_liftMetric},
                onSelectionChanged: (s) =>
                    setState(() => _liftMetric = s.first),
              ),
              const SizedBox(height: 8),
              SegmentedButton<_DateRangeFilter>(
                style: const ButtonStyle(visualDensity: VisualDensity.compact),
                segments: const <ButtonSegment<_DateRangeFilter>>[
                  ButtonSegment<_DateRangeFilter>(
                    value: _DateRangeFilter.m1,
                    label: Text('1M'),
                  ),
                  ButtonSegment<_DateRangeFilter>(
                    value: _DateRangeFilter.m3,
                    label: Text('3M'),
                  ),
                  ButtonSegment<_DateRangeFilter>(
                    value: _DateRangeFilter.y1,
                    label: Text('1Y'),
                  ),
                  ButtonSegment<_DateRangeFilter>(
                    value: _DateRangeFilter.all,
                    label: Text('All'),
                  ),
                ],
                selected: <_DateRangeFilter>{_liftRange},
                onSelectionChanged: (s) => setState(() => _liftRange = s.first),
              ),
              const SizedBox(height: 12),
              OpenGymLineChart(
                values: points,
                dates: dates,
                rirs: _liftMetric == _LiftChartMetric.volume ? null : rirs,
                unit: unit,
              ),
              if (_liftMetric != _LiftChartMetric.volume) ...<Widget>[
                const SizedBox(height: 6),
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.opacity,
                      size: 14,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Dot opacity reflects RIR: solid = RIR 0 (max effort), lighter = more reps in reserve.',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      // Strength levels & About you
      Card(
        child: ListTile(
          leading: Icon(
            Icons.military_tech_outlined,
            color: colorScheme.primary,
          ),
          title: Text(
            strengthLevel != null
                ? 'Strength level: $strengthLevel'
                : 'Strength levels',
          ),
          subtitle: Text(
            prefs.aboutYouSex != null || prefs.aboutYouBirthYear != null
                ? '${prefs.aboutYouSex ?? 'Any'} • '
                      '${prefs.aboutYouBirthYear != null ? 'Born ${prefs.aboutYouBirthYear}' : 'No birth year'}'
                      '${ratioToBw != null ? ' • ${ratioToBw.toStringAsFixed(2)}× BW' : ''}'
                : 'Add sex & birth year to calibrate strength standards.',
          ),
          trailing: TextButton(
            onPressed: () => _showAboutYouDialog(context),
            child: const Text('About you'),
          ),
        ),
      ),
      const SizedBox(height: 16),
      ..._buildMuscleMapSection(context, history),
    ];
  }

  Future<void> _showAboutYouDialog(BuildContext context) async {
    final prefs = widget.controller.preferences;
    var sex = prefs.aboutYouSex ?? 'male';
    final yearCtrl = TextEditingController(
      text: prefs.aboutYouBirthYear?.toString() ?? '',
    );

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: const Text('About you'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              SegmentedButton<String>(
                segments: const <ButtonSegment<String>>[
                  ButtonSegment<String>(value: 'male', label: Text('Male')),
                  ButtonSegment<String>(value: 'female', label: Text('Female')),
                ],
                selected: <String>{sex},
                onSelectionChanged: (s) => setDialogState(() => sex = s.first),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: yearCtrl,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Birth year (e.g. 1994)',
                  border: OutlineInputBorder(),
                ),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );

    if (saved == true) {
      final year = int.tryParse(yearCtrl.text.trim());
      await widget.controller.savePreferences(
        prefs.copyWith(aboutYouSex: sex, aboutYouBirthYear: year),
      );
    }
  }

  List<Widget> _buildMuscleMapSection(
    BuildContext context,
    List<WorkoutLog> history,
  ) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final prefs = widget.controller.preferences;
    final exercises = widget.controller.exercises;
    final byId = <String, Exercise>{for (final e in exercises) e.id: e};

    return <Widget>[
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text('Muscle Map', style: theme.textTheme.titleLarge),
          if (_selectedMuscleKey != null)
            TextButton(
              onPressed: () => setState(() => _selectedMuscleKey = null),
              child: const Text('Clear filter'),
            ),
        ],
      ),
      const SizedBox(height: 8),
      SegmentedButton<_MuscleMapMode>(
        segments: const <ButtonSegment<_MuscleMapMode>>[
          ButtonSegment<_MuscleMapMode>(
            value: _MuscleMapMode.sets,
            label: Text('Sets'),
          ),
          ButtonSegment<_MuscleMapMode>(
            value: _MuscleMapMode.fatigue,
            label: Text('Fatigue'),
          ),
          ButtonSegment<_MuscleMapMode>(
            value: _MuscleMapMode.strength,
            label: Text('Strength'),
          ),
        ],
        selected: <_MuscleMapMode>{_muscleMapMode},
        onSelectionChanged: (s) => setState(() {
          _muscleMapMode = s.first;
          _selectedMuscleKey = null;
        }),
      ),
      const SizedBox(height: 12),
      if (_muscleMapMode == _MuscleMapMode.sets)
        ..._buildMuscleSetsMode(context, history, prefs, byId, colorScheme)
      else if (_muscleMapMode == _MuscleMapMode.fatigue)
        ..._buildMuscleFatigueMode(context, colorScheme)
      else
        ..._buildMuscleStrengthMode(context, history, byId, colorScheme),
    ];
  }

  List<Widget> _buildMuscleSetsMode(
    BuildContext context,
    List<WorkoutLog> history,
    OpenGymPreferences prefs,
    Map<String, Exercise> byId,
    ColorScheme colorScheme,
  ) {
    final theme = Theme.of(context);
    final now = DateTime.now();
    final refDay = now.add(Duration(days: _muscleWeekOffset * 7));
    final weekStartUtc = OpenGymAnalyticsService.startOfWeek(
      refDay,
      weekStartsOn: prefs.weekStartsOn,
    );
    final weekEndUtc = weekStartUtc.add(const Duration(days: 7));
    final weekLabel = 'Week of ${weekStartUtc.month}/${weekStartUtc.day}';

    final rawCredits = <String, double>{};
    final exerciseContrib = <String, List<({String name, double sets})>>{};

    if (_muscleSetsPlanned) {
      // Planned sets from weeklySchedule (or rotationSequence if flexible)
      final plannedTemplateIds = <String>[
        for (final list in prefs.weeklySchedule.values) ...list,
        if (prefs.weeklySchedule.isEmpty) ...prefs.rotationSequence,
      ];
      final templatesById = {
        for (final t in widget.controller.templates) t.id: t,
      };
      for (final tid in plannedTemplateIds) {
        final tpl = templatesById[tid];
        if (tpl == null) continue;
        for (final te in tpl.entries) {
          final ex = byId[te.exerciseId];
          final dummyEntry = WorkoutEntry(
            exerciseId: te.exerciseId,
            exerciseName: te.exerciseName,
            bodyPart: te.bodyPart,
            equipment: te.equipment,
            sets: const [],
          );
          final weights = widget.controller.analytics.muscleWeightsForEntry(
            dummyEntry,
            exercise: ex,
          );
          for (final w in weights.entries) {
            if (w.value <= 0) continue;
            final credit = te.targetSets * w.value;
            final canon = BodyMapWidget.canonicalMuscleFor(w.key);
            rawCredits[canon] = (rawCredits[canon] ?? 0) + credit;
            exerciseContrib
                .putIfAbsent(canon, () => <({String name, double sets})>[])
                .add((name: te.exerciseName, sets: credit));
          }
        }
      }
    } else {
      for (final log in history) {
        final dt = DateTime.tryParse(log.startedAt)?.toUtc();
        if (dt == null ||
            dt.isBefore(weekStartUtc) ||
            !dt.isBefore(weekEndUtc)) {
          continue;
        }
        for (final entry in log.entries) {
          final completedCount = entry.sets
              .where(
                (s) =>
                    s.isCompleted &&
                    (prefs.countWarmupsInVolume || !s.isWarmup),
              )
              .length;
          if (completedCount == 0) continue;
          final weights = widget.controller.analytics.muscleWeightsForEntry(
            entry,
            exercise: byId[entry.exerciseId],
          );
          for (final w in weights.entries) {
            if (w.value <= 0) continue;
            final credit = completedCount * w.value;
            final canon = BodyMapWidget.canonicalMuscleFor(w.key);
            rawCredits[canon] = (rawCredits[canon] ?? 0) + credit;
            exerciseContrib
                .putIfAbsent(canon, () => <({String name, double sets})>[])
                .add((name: entry.exerciseName, sets: credit));
          }
        }
      }
    }

    return <Widget>[
      Row(
        children: <Widget>[
          SegmentedButton<bool>(
            style: const ButtonStyle(visualDensity: VisualDensity.compact),
            segments: const <ButtonSegment<bool>>[
              ButtonSegment<bool>(value: false, label: Text('Completed')),
              ButtonSegment<bool>(value: true, label: Text('Planned')),
            ],
            selected: <bool>{_muscleSetsPlanned},
            onSelectionChanged: (s) =>
                setState(() => _muscleSetsPlanned = s.first),
          ),
          const Spacer(),
          IconButton(
            tooltip: 'Previous week',
            icon: const Icon(Icons.chevron_left),
            onPressed: _muscleSetsPlanned
                ? null
                : () => setState(() => _muscleWeekOffset--),
          ),
          Text(
            _muscleSetsPlanned ? 'Period: Week' : weekLabel,
            style: theme.textTheme.labelMedium,
          ),
          IconButton(
            tooltip: 'Next week',
            icon: const Icon(Icons.chevron_right),
            onPressed: _muscleSetsPlanned || _muscleWeekOffset >= 0
                ? null
                : () => setState(() => _muscleWeekOffset++),
          ),
        ],
      ),
      const SizedBox(height: 8),
      BodyMapWidget(
        weeklySetsByBodyPart: widget.controller.weeklySetsByBodyPart,
        muscleCredits: rawCredits,
        showHeader: false,
        selectedMuscles: _selectedMuscleKey == null
            ? null
            : <String>{_selectedMuscleKey!},
        onToggleMuscle: (m) => setState(
          () => _selectedMuscleKey = _selectedMuscleKey == m ? null : m,
        ),
      ),
      const SizedBox(height: 10),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                _selectedMuscleKey != null
                    ? 'Breakdown: $_selectedMuscleKey'
                    : 'MEV / MRV Weekly Volume (20-muscle credit)',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (_selectedMuscleKey != null) ...<Widget>[
                ...(exerciseContrib[_selectedMuscleKey!] ??
                        const <({String name, double sets})>[])
                    .map(
                      (c) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(c.name),
                        trailing: Text('${c.sets.toStringAsFixed(1)} sets'),
                      ),
                    ),
                if ((exerciseContrib[_selectedMuscleKey!] ?? const []).isEmpty)
                  Text(
                    'No sets logged for $_selectedMuscleKey in this week.',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
              ] else
                ...BodyMapWidget.twentyMuscles.map((m) {
                  final val = rawCredits[m.key] ?? 0.0;
                  final range =
                      prefs.weeklyMuscleRanges[m.rangeKey] ??
                      const <int>[6, 16];
                  final mev = range[0];
                  final mrv = range[1];
                  final barVal = mrv > 0 ? (val / mrv).clamp(0.0, 1.0) : 0.0;
                  final barColor = val < mev
                      ? colorScheme.primary
                      : val <= mrv
                      ? Colors.green
                      : colorScheme.error;
                  return InkWell(
                    onTap: () => setState(() => _selectedMuscleKey = m.key),
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 5),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: <Widget>[
                              Text(m.label, style: theme.textTheme.bodySmall),
                              Text(
                                '${val.toStringAsFixed(1)} / $mev–$mrv sets',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 3),
                          LinearProgressIndicator(
                            value: barVal,
                            color: barColor,
                            borderRadius: BorderRadius.circular(4),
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
    ];
  }

  List<Widget> _buildMuscleFatigueMode(
    BuildContext context,
    ColorScheme colorScheme,
  ) {
    final theme = Theme.of(context);
    final fatigueMap = widget.controller.muscleFatigueAndReadiness;
    final canonicalColors = <String, Color>{};
    final items = <MuscleFatigueStatus>[];

    for (final entry in fatigueMap.entries) {
      final canon = BodyMapWidget.canonicalMuscleFor(entry.key);
      final status = entry.value;
      items.add(status);
      final color = status.isReady
          ? Colors.green.withValues(alpha: 0.65)
          : status.fatiguePercent >= 60
          ? colorScheme.error.withValues(alpha: 0.85)
          : Colors.orange.withValues(alpha: 0.75);
      canonicalColors[canon] = color;
    }
    items.sort((a, b) => b.fatiguePercent.compareTo(a.fatiguePercent));

    return <Widget>[
      BodyMapWidget(
        weeklySetsByBodyPart: widget.controller.weeklySetsByBodyPart,
        muscleColors: canonicalColors,
        showHeader: false,
      ),
      const SizedBox(height: 10),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                'Recovery & Readiness',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (items.isEmpty)
                Text(
                  'All muscles are fresh and READY.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                )
              else
                ...items.map(
                  (item) => ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    title: Text(item.muscle),
                    subtitle: LinearProgressIndicator(
                      value: (item.readinessPercent / 100.0).clamp(0.0, 1.0),
                      color: item.isReady ? Colors.green : Colors.orange,
                      borderRadius: BorderRadius.circular(4),
                    ),
                    trailing: Text(
                      item.readyLabel,
                      style: theme.textTheme.labelSmall?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: item.isReady ? Colors.green : colorScheme.error,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    ];
  }

  List<Widget> _buildMuscleStrengthMode(
    BuildContext context,
    List<WorkoutLog> history,
    Map<String, Exercise> byId,
    ColorScheme colorScheme,
  ) {
    final theme = Theme.of(context);
    final retentionByEx = widget.controller.analytics.exerciseStrengthRetention(
      history,
    );

    final muscleColors = <String, Color>{};
    final muscleExercises = <String, List<({String name, double retention})>>{};

    for (final log in history) {
      for (final entry in log.entries) {
        final ret = retentionByEx[entry.exerciseId];
        if (ret == null) continue;
        final ex = byId[entry.exerciseId];
        final rawTarget = (ex != null && ex.target.isNotEmpty)
            ? ex.target
            : entry.bodyPart;
        final canon = BodyMapWidget.canonicalMuscleFor(rawTarget);
        final list = muscleExercises.putIfAbsent(
          canon,
          () => <({String name, double retention})>[],
        );
        if (!list.any((e) => e.name == entry.exerciseName)) {
          list.add((name: entry.exerciseName, retention: ret));
        }
        final prevColor = muscleColors[canon];
        if (prevColor == null) {
          muscleColors[canon] = ret >= 0.90
              ? Colors.green.withValues(alpha: 0.8)
              : ret >= 0.70
              ? Colors.amber.withValues(alpha: 0.8)
              : colorScheme.error.withValues(alpha: 0.8);
        }
      }
    }

    final selectedList = _selectedMuscleKey != null
        ? (muscleExercises[_selectedMuscleKey!] ??
              const <({String name, double retention})>[])
        : <({String name, double retention})>[
            for (final list in muscleExercises.values) ...list,
          ];

    return <Widget>[
      BodyMapWidget(
        weeklySetsByBodyPart: widget.controller.weeklySetsByBodyPart,
        muscleColors: muscleColors,
        showHeader: false,
        selectedMuscles: _selectedMuscleKey == null
            ? null
            : <String>{_selectedMuscleKey!},
        onToggleMuscle: (m) => setState(
          () => _selectedMuscleKey = _selectedMuscleKey == m ? null : m,
        ),
      ),
      const SizedBox(height: 10),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                _selectedMuscleKey != null
                    ? 'Retained Strength: $_selectedMuscleKey'
                    : 'Retained Strength (1.0 full → 0.5 floor)',
                style: theme.textTheme.titleSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              if (selectedList.isEmpty)
                Text(
                  'Tap a muscle or log exercises to track strength retention.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                )
              else
                ...selectedList
                    .take(10)
                    .map(
                      (e) => ListTile(
                        dense: true,
                        contentPadding: EdgeInsets.zero,
                        title: Text(e.name),
                        trailing: Text(
                          '${(e.retention * 100).round()}%',
                          style: theme.textTheme.labelMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                            color: e.retention >= 0.90
                                ? Colors.green
                                : e.retention >= 0.70
                                ? Colors.amber.shade800
                                : colorScheme.error,
                          ),
                        ),
                      ),
                    ),
            ],
          ),
        ),
      ),
    ];
  }

  // ── Effort Tab ───────────────────────────────────────────────────────────

  DateTime? _effortCutoff(DateTime now) {
    switch (_effortRange) {
      case _EffortRangeFilter.d30:
        return now.subtract(const Duration(days: 30));
      case _EffortRangeFilter.d90:
        return now.subtract(const Duration(days: 90));
      case _EffortRangeFilter.y1:
        return now.subtract(const Duration(days: 365));
      case _EffortRangeFilter.all:
        return null;
    }
  }

  List<Widget> _buildEffort(BuildContext context, List<WorkoutLog> history) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final prefs = widget.controller.preferences;
    final now = DateTime.now();
    final cutoff = _effortCutoff(now);

    final filteredHistory = cutoff == null
        ? history
        : history.where((log) {
            final dt = DateTime.tryParse(log.startedAt)?.toLocal();
            return dt != null && !dt.isBefore(cutoff);
          }).toList();

    int totalSets = 0;
    int failureSets = 0;
    int ratedSets = 0;
    double rirSum = 0;
    final rirBuckets = List<int>.filled(5, 0); // 0, 1, 2, 3, 4+
    final timeByExercise = <String, int>{};
    final weeklyEffort = <String, ({double rirSum, int count, int hardSets})>{};

    for (final log in filteredHistory) {
      final dt = DateTime.tryParse(log.startedAt)?.toLocal();
      final weekKey = dt != null
          ? OpenGymAnalyticsService.weekKeyFor(
              dt,
              weekStartsOn: prefs.weekStartsOn,
            )
          : null;
      final entryCount = log.entries.isEmpty ? 1 : log.entries.length;
      final perEntrySec = log.durationSeconds ~/ entryCount;
      for (final entry in log.entries) {
        timeByExercise[entry.exerciseName] =
            (timeByExercise[entry.exerciseName] ?? 0) + perEntrySec;
        for (final s in entry.sets) {
          if (!s.isCompleted || (!prefs.countWarmupsInVolume && s.isWarmup)) {
            continue;
          }
          totalSets++;
          final isHard = s.isFailure || (s.rpe != null && s.rpe! >= 9.5);
          if (isHard) failureSets++;
          final effectiveRir =
              s.rir ?? (s.rpe != null ? (10 - s.rpe!).round() : null);
          if (effectiveRir != null) {
            ratedSets++;
            rirSum += effectiveRir;
            final bucket = effectiveRir.clamp(0, 4);
            rirBuckets[bucket]++;
          }
          if (weekKey != null) {
            final prev =
                weeklyEffort[weekKey] ?? (rirSum: 0.0, count: 0, hardSets: 0);
            weeklyEffort[weekKey] = (
              rirSum: prev.rirSum + (effectiveRir ?? 0),
              count: prev.count + (effectiveRir != null ? 1 : 0),
              hardSets: prev.hardSets + (isHard ? 1 : 0),
            );
          }
        }
      }
    }

    final sortedWeekKeys = weeklyEffort.keys.toList()..sort();
    final weekDates = <DateTime>[];
    final weekValues = <double>[];
    for (final wk in sortedWeekKeys) {
      final parts = wk.split('-');
      if (parts.length == 3) {
        weekDates.add(
          DateTime(
            int.parse(parts[0]),
            int.parse(parts[1]),
            int.parse(parts[2]),
          ),
        );
        final agg = weeklyEffort[wk]!;
        weekValues.add(
          agg.count > 0 ? agg.rirSum / agg.count : agg.hardSets.toDouble(),
        );
      }
    }

    final sortedTimes = timeByExercise.entries.toList()
      ..sort((a, b) => b.value.compareTo(a.value));
    final maxSec = sortedTimes.isNotEmpty && sortedTimes.first.value > 0
        ? sortedTimes.first.value
        : 1;
    final avgRir = ratedSets > 0 ? rirSum / ratedSets : null;

    return <Widget>[
      Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: <Widget>[
          Text('Effort', style: theme.textTheme.titleLarge),
          TextButton.icon(
            icon: const Icon(Icons.tune, size: 18),
            label: const Text('Customize · Stats'),
            onPressed: () => _showCustomizeStatsModal(context),
          ),
        ],
      ),
      const SizedBox(height: 8),
      SegmentedButton<_EffortRangeFilter>(
        style: const ButtonStyle(visualDensity: VisualDensity.compact),
        segments: const <ButtonSegment<_EffortRangeFilter>>[
          ButtonSegment<_EffortRangeFilter>(
            value: _EffortRangeFilter.d30,
            label: Text('30d'),
          ),
          ButtonSegment<_EffortRangeFilter>(
            value: _EffortRangeFilter.d90,
            label: Text('90d'),
          ),
          ButtonSegment<_EffortRangeFilter>(
            value: _EffortRangeFilter.y1,
            label: Text('1Y'),
          ),
          ButtonSegment<_EffortRangeFilter>(
            value: _EffortRangeFilter.all,
            label: Text('All'),
          ),
        ],
        selected: <_EffortRangeFilter>{_effortRange},
        onSelectionChanged: (s) => setState(() => _effortRange = s.first),
      ),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                avgRir != null
                    ? '${avgRir.toStringAsFixed(1)} RIR average effort'
                    : '$failureSets / $totalSets hard sets',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                ratedSets > 0
                    ? '$ratedSets of $totalSets finished sets rated • $failureSets to failure'
                    : 'Rate sets with RIR or RPE in workout settings to track effort.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: totalSets > 0 ? failureSets / totalSets : 0,
                borderRadius: BorderRadius.circular(4),
              ),
              if (ratedSets > 0) ...<Widget>[
                const SizedBox(height: 14),
                Text('Where the sets land', style: theme.textTheme.labelMedium),
                const SizedBox(height: 6),
                ClipRRect(
                  borderRadius: BorderRadius.circular(6),
                  child: SizedBox(
                    height: 12,
                    child: Row(
                      children: <Widget>[
                        for (var b = 0; b < 5; b++)
                          if (rirBuckets[b] > 0)
                            Expanded(
                              flex: rirBuckets[b],
                              child: Container(
                                color: <Color>[
                                  colorScheme.error,
                                  colorScheme.secondary,
                                  colorScheme.primary,
                                  colorScheme.tertiary,
                                  colorScheme.surfaceContainerHighest,
                                ][b],
                              ),
                            ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 10,
                  children:
                      <String>['RIR 0', 'RIR 1', 'RIR 2', 'RIR 3', 'RIR 4+']
                          .asMap()
                          .entries
                          .map(
                            (e) => Text(
                              '${e.value}: ${rirBuckets[e.key]}',
                              style: theme.textTheme.labelSmall,
                            ),
                          )
                          .toList(),
                ),
              ],
            ],
          ),
        ),
      ),
      const SizedBox(height: 12),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('Week by week', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              OpenGymLineChart(
                values: weekValues,
                dates: weekDates,
                unit: ratedSets > 0 ? 'RIR' : 'hard sets',
              ),
            ],
          ),
        ),
      ),
      const SizedBox(height: 16),
      Card(
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text('Time per exercise', style: theme.textTheme.titleMedium),
              const SizedBox(height: 12),
              if (sortedTimes.isEmpty)
                Text(
                  'Complete workouts to see time per exercise.',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                )
              else
                ...sortedTimes.take(6).map((e) {
                  final mins = (e.value / 60).ceil();
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Expanded(child: Text(e.key)),
                            Text('$mins min'),
                          ],
                        ),
                        const SizedBox(height: 4),
                        LinearProgressIndicator(
                          value: (e.value / maxSec).clamp(0.05, 1.0),
                          borderRadius: BorderRadius.circular(4),
                        ),
                      ],
                    ),
                  );
                }),
            ],
          ),
        ),
      ),
      if (filteredHistory.any(
        (w) => w.caloriesKcal != null || w.avgHeartRateBpm != null,
      )) ...<Widget>[
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Text(
                  'Workout Calories & Heart Rate',
                  style: theme.textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                ...filteredHistory
                    .where(
                      (w) =>
                          w.caloriesKcal != null || w.avgHeartRateBpm != null,
                    )
                    .take(5)
                    .map(
                      (w) => ListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: Text(w.title),
                        subtitle: Text(
                          '${w.caloriesKcal != null ? '${w.caloriesKcal!.round()} kcal' : '—'}'
                          ' • '
                          '${w.avgHeartRateBpm != null ? 'Avg ${w.avgHeartRateBpm} bpm' : 'No HR'}'
                          '${w.maxHeartRateBpm != null ? ' (Max ${w.maxHeartRateBpm})' : ''}',
                        ),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ],
    ];
  }

  Future<void> _showCustomizeStatsModal(BuildContext context) async {
    var prefs = widget.controller.preferences;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (sheetCtx, setSheetState) {
          return ListView(
            shrinkWrap: true,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            children: <Widget>[
              Text(
                'Customize · Stats',
                style: Theme.of(sheetCtx).textTheme.titleLarge,
              ),
              const SizedBox(height: 12),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Count warm-ups in volume & sets'),
                value: prefs.countWarmupsInVolume,
                onChanged: (v) async {
                  prefs = prefs.copyWith(countWarmupsInVolume: v);
                  setSheetState(() {});
                  await widget.controller.savePreferences(prefs);
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Count bodyweight in lifts'),
                value: prefs.countBodyweightInLifts,
                onChanged: (v) async {
                  prefs = prefs.copyWith(countBodyweightInLifts: v);
                  setSheetState(() {});
                  await widget.controller.savePreferences(prefs);
                },
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('1RM formula'),
                trailing: DropdownButton<String>(
                  value: prefs.oneRmFormula,
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem(value: 'epley', child: Text('Epley')),
                    DropdownMenuItem(value: 'brzycki', child: Text('Brzycki')),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    prefs = prefs.copyWith(oneRmFormula: v);
                    setSheetState(() {});
                    await widget.controller.savePreferences(prefs);
                  },
                ),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Week starts on'),
                trailing: DropdownButton<int>(
                  value: prefs.weekStartsOn,
                  items: const <DropdownMenuItem<int>>[
                    DropdownMenuItem(value: 1, child: Text('Monday')),
                    DropdownMenuItem(value: 6, child: Text('Saturday')),
                    DropdownMenuItem(value: 7, child: Text('Sunday')),
                  ],
                  onChanged: (v) async {
                    if (v == null) return;
                    prefs = prefs.copyWith(weekStartsOn: v);
                    setSheetState(() {});
                    await widget.controller.savePreferences(prefs);
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MiniStat extends StatelessWidget {
  const _MiniStat({required this.label, required this.value});

  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(height: 4),
        Text(
          value,
          style: theme.textTheme.titleLarge?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
      ],
    );
  }
}
