import 'package:flutter/material.dart';

import '../models/nutrition_targets.dart';
import '../models/nutrition_trends.dart';
import '../storage/food_tracker_repository.dart';
import 'food_snap_theme.dart';

/// Multi-day nutrition history, calorie/macro averages, streak, and adherence view.
class FoodTrendsScreen extends StatefulWidget {
  const FoodTrendsScreen({super.key, required this.repository, this.endDate});

  final FoodTrackerRepository repository;
  final DateTime? endDate;

  @override
  State<FoodTrendsScreen> createState() => _FoodTrendsScreenState();
}

class _FoodTrendsScreenState extends State<FoodTrendsScreen> {
  int _selectedDays = 7;
  NutritionTrendsSummary? _trends;
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() => _loading = true);
    final logs = await widget.repository.loadMealLogs();
    final targets = await widget.repository.loadNutritionTargets();
    final computed = NutritionTrendsSummary.compute(
      logs: logs,
      targets: targets,
      days: _selectedDays,
      endDate: widget.endDate,
    );
    if (!mounted) return;
    setState(() {
      _trends = computed;
      _loading = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final trends = _trends;

    return Scaffold(
      appBar: AppBar(title: const Text('Nutrition Trends')),
      body: _loading || trends == null
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              padding: EdgeInsets.fromLTRB(
                16,
                12,
                16,
                24 + MediaQuery.paddingOf(context).bottom,
              ),
              children: <Widget>[
                SegmentedButton<int>(
                  segments: const <ButtonSegment<int>>[
                    ButtonSegment<int>(value: 7, label: Text('7 Days')),
                    ButtonSegment<int>(value: 30, label: Text('30 Days')),
                  ],
                  selected: <int>{_selectedDays},
                  onSelectionChanged: (selection) {
                    setState(() => _selectedDays = selection.first);
                    _load();
                  },
                ),
                const SizedBox(height: 16),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: _statCard(
                        theme,
                        colorScheme,
                        'Avg kcal',
                        trends.averageKcal.round().toString(),
                        'Goal ${trends.targets.dailyKcalGoal.round()}',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _statCard(
                        theme,
                        colorScheme,
                        'Streak',
                        '${trends.loggingStreakDays}d',
                        '${trends.loggedDaysCount}/${trends.days} logged',
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: _statCard(
                        theme,
                        colorScheme,
                        'In Zone',
                        '${trends.zoneAdherencePercent.round()}%',
                        '${trends.targets.kcalZoneMin.round()}–${trends.targets.kcalZoneMax.round()}',
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Container(
                  decoration: FoodSnapTheme.cardDecoration(
                    colorScheme,
                    elevated: true,
                  ),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Daily Calories',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 14),
                      _TrendsBarChart(
                        points: trends.dailyPoints,
                        targets: trends.targets,
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 16),
                Container(
                  decoration: FoodSnapTheme.cardDecoration(
                    colorScheme,
                    elevated: false,
                  ),
                  padding: const EdgeInsets.all(16),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        'Average Daily Macros',
                        style: theme.textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceAround,
                        children: <Widget>[
                          _macroStat(
                            theme,
                            'Protein',
                            '${trends.averageProteinGrams.round()}g',
                            FoodSnapTheme.macroProtein,
                          ),
                          _macroStat(
                            theme,
                            'Carbs',
                            '${trends.averageCarbsGrams.round()}g',
                            FoodSnapTheme.macroCarb,
                          ),
                          _macroStat(
                            theme,
                            'Fat',
                            '${trends.averageFatGrams.round()}g',
                            FoodSnapTheme.macroFat,
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              ],
            ),
    );
  }

  Widget _statCard(
    ThemeData theme,
    ColorScheme colorScheme,
    String label,
    String value,
    String subtitle,
  ) {
    return Container(
      decoration: FoodSnapTheme.cardDecoration(colorScheme, elevated: true),
      padding: const EdgeInsets.all(12),
      child: Column(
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
              fontWeight: FontWeight.bold,
              fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
            ),
          ),
          const SizedBox(height: 2),
          Text(
            subtitle,
            style: theme.textTheme.labelSmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
            overflow: TextOverflow.ellipsis,
          ),
        ],
      ),
    );
  }

  Widget _macroStat(ThemeData theme, String label, String value, Color color) {
    return Column(
      children: <Widget>[
        Text(
          value,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.bold,
            color: color,
          ),
        ),
        const SizedBox(height: 2),
        Text(label, style: theme.textTheme.bodySmall),
      ],
    );
  }
}

class _TrendsBarChart extends StatelessWidget {
  const _TrendsBarChart({required this.points, required this.targets});

  final List<DailyTrendPoint> points;
  final NutritionTargets targets;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final maxPoint = points.fold<double>(
      targets.kcalZoneMax,
      (m, p) => p.kcal > m ? p.kcal : m,
    );
    final ceiling = (maxPoint > 0 ? maxPoint : 2000.0) * 1.1;

    return SizedBox(
      height: 150,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: points.map((p) {
          final ratio = (p.kcal / ceiling).clamp(0.0, 1.0);
          final color = !p.hasLogs
              ? colorScheme.surfaceContainerHighest
              : p.inZone
              ? FoodSnapTheme.success
              : p.kcal > targets.kcalZoneMax
              ? colorScheme.error
              : colorScheme.primary;
          return Expanded(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 2),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.end,
                children: <Widget>[
                  Expanded(
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: FractionallySizedBox(
                        heightFactor: p.hasLogs ? ratio.clamp(0.05, 1.0) : 0.04,
                        widthFactor: 0.8,
                        child: DecoratedBox(
                          decoration: BoxDecoration(
                            color: color,
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                      ),
                    ),
                  ),
                  if (points.length <= 10) ...<Widget>[
                    const SizedBox(height: 4),
                    Text(
                      '${p.date.month}/${p.date.day}',
                      style: Theme.of(context).textTheme.labelSmall?.copyWith(
                        fontSize: 9,
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
          );
        }).toList(),
      ),
    );
  }
}
