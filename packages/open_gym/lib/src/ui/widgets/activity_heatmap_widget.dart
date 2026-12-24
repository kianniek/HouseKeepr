import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../../models/workout_log.dart';
import '../../state/analytics_service.dart';

/// 12-month (52-week) GitHub-style workout consistency heatmap supporting both
/// session duration/time and total lifted volume modes, honoring [weekStartsOn].
class ActivityHeatmapWidget extends StatefulWidget {
  const ActivityHeatmapWidget({
    super.key,
    required this.history,
    this.byVolume = false,
    this.weekStartsOn = 1,
    this.weeks = 52,
    this.onToggleVolume,
  });

  final List<WorkoutLog> history;
  final bool byVolume;
  final int weekStartsOn;
  final int weeks;
  final ValueChanged<bool>? onToggleVolume;

  @override
  State<ActivityHeatmapWidget> createState() => _ActivityHeatmapWidgetState();
}

class _ActivityHeatmapWidgetState extends State<ActivityHeatmapWidget> {
  late bool _byVolume;

  @override
  void initState() {
    super.initState();
    _byVolume = widget.byVolume;
  }

  @override
  void didUpdateWidget(covariant ActivityHeatmapWidget oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.byVolume != widget.byVolume) {
      _byVolume = widget.byVolume;
    }
  }

  void _setMode(bool byVolume) {
    if (widget.onToggleVolume != null) {
      widget.onToggleVolume!(byVolume);
    }
    setState(() => _byVolume = byVolume);
  }

  static const List<String> _monthAbbr = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];

  String? _rowLabelFor(int rowOffset, int weekStartsOn) {
    final normalizedStart = weekStartsOn.clamp(1, 7);
    final weekday = ((normalizedStart - 1 + rowOffset) % 7) + 1;
    switch (weekday) {
      case DateTime.monday:
        return 'Mon';
      case DateTime.wednesday:
        return 'Wed';
      case DateTime.friday:
        return 'Fri';
      default:
        return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final valuesByDay = <String, double>{};

    for (final log in widget.history) {
      final dt = DateTime.tryParse(log.startedAt)?.toLocal();
      if (dt == null) continue;
      final key =
          '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}';
      final delta = _byVolume
          ? (log.totalVolume > 0 ? log.totalVolume : 1.0)
          : math.max(1.0, log.durationSeconds / 60.0);
      valuesByDay[key] = (valuesByDay[key] ?? 0) + delta;
    }

    final maxVal = valuesByDay.values.isEmpty
        ? 1.0
        : valuesByDay.values.reduce(math.max);

    final now = DateTime.now();
    final currentWeekStartUtc = OpenGymAnalyticsService.startOfWeek(
      now,
      weekStartsOn: widget.weekStartsOn,
    );
    final currentWeekStart = DateTime(
      currentWeekStartUtc.year,
      currentWeekStartUtc.month,
      currentWeekStartUtc.day,
    );
    final weeksCount = widget.weeks.clamp(12, 53);
    final gridStart = currentWeekStart.subtract(
      Duration(days: (weeksCount - 1) * 7),
    );
    final todayDate = DateTime(now.year, now.month, now.day);

    const double cellSize = 11.0;
    const double cellGap = 3.0;
    const double colWidth = cellSize + cellGap;

    return Card(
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
                        '12-Month Activity',
                        style: theme.textTheme.titleMedium,
                      ),
                      Text(
                        _byVolume
                            ? 'Lifted volume per day'
                            : 'Workout duration per day',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                SegmentedButton<bool>(
                  style: const ButtonStyle(
                    visualDensity: VisualDensity.compact,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  ),
                  segments: const <ButtonSegment<bool>>[
                    ButtonSegment<bool>(value: false, label: Text('Time')),
                    ButtonSegment<bool>(value: true, label: Text('Volume')),
                  ],
                  selected: <bool>{_byVolume},
                  onSelectionChanged: (s) => _setMode(s.first),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                // Mon / Wed / Fri row labels
                Padding(
                  padding: const EdgeInsets.only(top: 18, right: 6),
                  child: Column(
                    children: List<Widget>.generate(7, (d) {
                      final label = _rowLabelFor(d, widget.weekStartsOn);
                      return SizedBox(
                        height: colWidth,
                        width: 26,
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: label == null
                              ? null
                              : Text(
                                  label,
                                  style: theme.textTheme.labelSmall?.copyWith(
                                    fontSize: 10,
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                        ),
                      );
                    }),
                  ),
                ),
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    reverse: true,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        // Month labels row
                        SizedBox(
                          height: 16,
                          width: weeksCount * colWidth,
                          child: Stack(
                            children: <Widget>[
                              for (var w = 0; w < weeksCount; w++)
                                if (w == 0 ||
                                    gridStart
                                            .add(Duration(days: w * 7))
                                            .month !=
                                        gridStart
                                            .add(Duration(days: (w - 1) * 7))
                                            .month)
                                  Positioned(
                                    left: w * colWidth,
                                    top: 0,
                                    child: Text(
                                      _monthAbbr[gridStart
                                              .add(Duration(days: w * 7))
                                              .month -
                                          1],
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            fontSize: 10,
                                            color:
                                                colorScheme.onSurfaceVariant,
                                          ),
                                    ),
                                  ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 2),
                        // 52-week grid
                        Row(
                          children: List<Widget>.generate(weeksCount, (w) {
                            return Padding(
                              padding: const EdgeInsets.only(right: cellGap),
                              child: Column(
                                children: List<Widget>.generate(7, (d) {
                                  final day = gridStart.add(
                                    Duration(days: w * 7 + d),
                                  );
                                  final isFuture = day.isAfter(todayDate);
                                  final key =
                                      '${day.year}-${day.month.toString().padLeft(2, '0')}-${day.day.toString().padLeft(2, '0')}';
                                  final val = isFuture
                                      ? 0.0
                                      : (valuesByDay[key] ?? 0.0);
                                  final ratio = maxVal > 0
                                      ? (val / maxVal)
                                      : 0.0;
                                  final color = isFuture
                                      ? colorScheme.surfaceContainerHighest
                                            .withValues(alpha: 0.35)
                                      : val <= 0
                                      ? colorScheme.surfaceContainerHighest
                                      : colorScheme.primary.withValues(
                                          alpha: (0.30 + ratio * 0.70).clamp(
                                            0.30,
                                            1.0,
                                          ),
                                        );
                                  final tip = val <= 0
                                      ? '$key: Rest'
                                      : _byVolume
                                      ? '$key: ${val.toStringAsFixed(0)} vol'
                                      : '$key: ${val.round()} min';
                                  return Padding(
                                    padding: const EdgeInsets.only(
                                      bottom: cellGap,
                                    ),
                                    child: Tooltip(
                                      message: tip,
                                      child: Container(
                                        width: cellSize,
                                        height: cellSize,
                                        decoration: BoxDecoration(
                                          color: color,
                                          borderRadius: BorderRadius.circular(
                                            2.5,
                                          ),
                                        ),
                                      ),
                                    ),
                                  );
                                }),
                              ),
                            );
                          }),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                Text(
                  'Less',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(width: 4),
                for (final alpha in <double>[0.0, 0.30, 0.55, 0.80, 1.0])
                  Container(
                    width: 10,
                    height: 10,
                    margin: const EdgeInsets.symmetric(horizontal: 1.5),
                    decoration: BoxDecoration(
                      color: alpha == 0.0
                          ? colorScheme.surfaceContainerHighest
                          : colorScheme.primary.withValues(alpha: alpha),
                      borderRadius: BorderRadius.circular(2),
                    ),
                  ),
                const SizedBox(width: 4),
                Text(
                  'More',
                  style: theme.textTheme.labelSmall?.copyWith(
                    fontSize: 10,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
