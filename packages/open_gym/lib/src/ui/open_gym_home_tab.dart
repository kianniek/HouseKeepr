part of 'open_gym_dashboard_screen.dart';

class _HomeTab extends StatefulWidget {
  const _HomeTab({
    required this.controller,
    required this.onExitModule,
    required this.onChooseWorkout,
    required this.onStartTemplate,
  });

  final OpenGymController controller;
  final VoidCallback onExitModule;
  final VoidCallback onChooseWorkout;
  final ValueChanged<WorkoutTemplate> onStartTemplate;

  @override
  State<_HomeTab> createState() => _HomeTabState();
}

class _HomeTabState extends State<_HomeTab> {
  static const List<String> _defaultCardOrder = <String>[
    'body_weight',
    'body_measurements',
    'streak',
  ];

  int _weekOffset = 0;

  OpenGymController get controller => widget.controller;

  String _formattedToday() {
    final now = DateTime.now();
    const days = <String>[
      'Monday',
      'Tuesday',
      'Wednesday',
      'Thursday',
      'Friday',
      'Saturday',
      'Sunday',
    ];
    const months = <String>[
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    return '${days[now.weekday - 1]} ${now.day} ${months[now.month - 1]}';
  }

  String _isoDate(DateTime dt) {
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '${dt.year}-$m-$d';
  }

  List<({String id, String state})> _homeCardConfigs() {
    final raw = controller.preferences.liveWidgetConfig['homeCards'];
    final seen = <String>{};
    final result = <({String id, String state})>[];
    if (raw is List) {
      for (final item in raw) {
        if (item is Map) {
          final id = item['id'] as String?;
          final state = (item['state'] as String?) ?? 'shown';
          if (id != null && _defaultCardOrder.contains(id) && seen.add(id)) {
            result.add((id: id, state: state));
          }
        }
      }
    }
    for (final id in _defaultCardOrder) {
      if (seen.add(id)) {
        result.add((id: id, state: 'shown'));
      }
    }
    return result;
  }

  Future<void> _saveHomeCardConfigs(
    List<({String id, String state})> configs,
  ) async {
    final nextConfig = Map<String, dynamic>.from(
      controller.preferences.liveWidgetConfig,
    );
    nextConfig['homeCards'] = configs
        .map((c) => <String, String>{'id': c.id, 'state': c.state})
        .toList();
    await controller.savePreferences(
      controller.preferences.copyWith(liveWidgetConfig: nextConfig),
    );
  }

  Future<void> _showDayRescheduleSheet(DateTime day) async {
    final dateIso = _isoDate(day);
    final override = controller.preferences.dayOverrides[dateIso];
    final defaultRoutines = controller.routinesForWeekday(day.weekday);
    const months = <String>[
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
    const days = <String>['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    final label =
        '${days[day.weekday - 1]} ${day.day} ${months[day.month - 1]}';

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetCtx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: <Widget>[
          Text(
            'Reschedule · $label',
            style: Theme.of(
              sheetCtx,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            override == 'rest'
                ? 'Currently set to Rest day'
                : override != null
                ? 'Custom routine assigned for this date'
                : defaultRoutines.isNotEmpty
                ? 'Default: ${defaultRoutines.map((t) => t.name).join(', ')}'
                : 'Default: Rest day',
            style: Theme.of(sheetCtx).textTheme.bodySmall?.copyWith(
              color: Theme.of(sheetCtx).colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          if (override != null)
            ListTile(
              leading: const Icon(Icons.restore),
              title: const Text('Reset to weekly schedule'),
              onTap: () async {
                await controller.setDayOverride(dateIso, null);
                if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
              },
            ),
          ListTile(
            leading: const Icon(Icons.hotel_outlined),
            title: const Text('Rest day'),
            trailing: override == 'rest'
                ? Icon(
                    Icons.check,
                    color: Theme.of(sheetCtx).colorScheme.primary,
                  )
                : null,
            onTap: () async {
              await controller.setDayOverride(dateIso, 'rest');
              if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
            },
          ),
          const Divider(),
          ...controller.templates.map((t) {
            final selected = override == t.id;
            return ListTile(
              leading: RoutineGlyphBadge(iconKey: t.iconKey, size: 32),
              title: Text(t.name),
              subtitle: Text('${t.entries.length} exercises'),
              trailing: selected
                  ? Icon(
                      Icons.check,
                      color: Theme.of(sheetCtx).colorScheme.primary,
                    )
                  : null,
              onTap: () async {
                await controller.setDayOverride(dateIso, t.id);
                if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
              },
            );
          }),
        ],
      ),
    );
  }

  Future<void> _showStreakCalendarModal() async {
    DateTime displayedMonth = DateTime(
      DateTime.now().year,
      DateTime.now().month,
    );
    final loggedDays = controller.history
        .map((w) => DateTime.tryParse(w.startedAt)?.toLocal())
        .whereType<DateTime>()
        .map(_isoDate)
        .toSet();

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final theme = Theme.of(context);
          final colorScheme = theme.colorScheme;
          final prefs = controller.preferences;
          final streak = controller.weeklyStreak;
          final currentWeekKey = OpenGymAnalyticsService.weekKeyFor(
            DateTime.now(),
            weekStartsOn: prefs.weekStartsOn,
          );
          final isCurrentWeekFrozen = prefs.streakFreezes.contains(
            currentWeekKey,
          );

          const monthNames = <String>[
            'January',
            'February',
            'March',
            'April',
            'May',
            'June',
            'July',
            'August',
            'September',
            'October',
            'November',
            'December',
          ];
          final firstOfMonth = DateTime(
            displayedMonth.year,
            displayedMonth.month,
            1,
          );
          final daysInMonth = DateTime(
            displayedMonth.year,
            displayedMonth.month + 1,
            0,
          ).day;
          final leadingEmpty =
              (firstOfMonth.weekday - prefs.weekStartsOn + 7) % 7;

          const dayHeaders = <String>['M', 'T', 'W', 'T', 'F', 'S', 'S'];
          final orderedHeaders = List<String>.generate(
            7,
            (i) => dayHeaders[(prefs.weekStartsOn - 1 + i) % 7],
          );

          return Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Streak & Calendar',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Card.filled(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: <Widget>[
                              Text(
                                '${streak.currentWeeks}w',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: colorScheme.primary,
                                ),
                              ),
                              Text(
                                'Current streak',
                                style: theme.textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Card.filled(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: <Widget>[
                              Text(
                                '${streak.longestWeeks}w',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                'Best streak',
                                style: theme.textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Card.filled(
                        child: Padding(
                          padding: const EdgeInsets.all(12),
                          child: Column(
                            children: <Widget>[
                              Text(
                                '${prefs.streakFreezes.length}',
                                style: theme.textTheme.headlineSmall?.copyWith(
                                  fontWeight: FontWeight.w700,
                                  color: colorScheme.tertiary,
                                ),
                              ),
                              Text(
                                'Freezes used',
                                style: theme.textTheme.labelSmall,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    IconButton(
                      icon: const Icon(Icons.chevron_left),
                      onPressed: () => setSheetState(() {
                        displayedMonth = DateTime(
                          displayedMonth.year,
                          displayedMonth.month - 1,
                        );
                      }),
                    ),
                    Text(
                      '${monthNames[displayedMonth.month - 1]} ${displayedMonth.year}',
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.chevron_right),
                      onPressed: () => setSheetState(() {
                        displayedMonth = DateTime(
                          displayedMonth.year,
                          displayedMonth.month + 1,
                        );
                      }),
                    ),
                  ],
                ),
                Row(
                  children: orderedHeaders
                      .map(
                        (h) => Expanded(
                          child: Center(
                            child: Text(
                              h,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      )
                      .toList(),
                ),
                const SizedBox(height: 6),
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 7,
                    mainAxisSpacing: 4,
                    crossAxisSpacing: 4,
                  ),
                  itemCount: leadingEmpty + daysInMonth,
                  itemBuilder: (_, idx) {
                    if (idx < leadingEmpty) return const SizedBox.shrink();
                    final dayNum = idx - leadingEmpty + 1;
                    final dt = DateTime(
                      displayedMonth.year,
                      displayedMonth.month,
                      dayNum,
                    );
                    final key = _isoDate(dt);
                    final trained = loggedDays.contains(key);
                    final isToday = key == _isoDate(DateTime.now());
                    return Container(
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: trained
                            ? colorScheme.primary
                            : isToday
                            ? colorScheme.primaryContainer
                            : Colors.transparent,
                      ),
                      child: Text(
                        '$dayNum',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: trained
                              ? colorScheme.onPrimary
                              : isToday
                              ? colorScheme.onPrimaryContainer
                              : null,
                          fontWeight: (trained || isToday)
                              ? FontWeight.w700
                              : null,
                        ),
                      ),
                    );
                  },
                ),
                const SizedBox(height: 12),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: const Icon(Icons.ac_unit_outlined),
                  title: const Text('Protect this week with a streak freeze'),
                  subtitle: Text('Week of $currentWeekKey'),
                  value: isCurrentWeekFrozen,
                  onChanged: (val) async {
                    final next = List<String>.from(prefs.streakFreezes);
                    if (val) {
                      if (!next.contains(currentWeekKey)) {
                        next.add(currentWeekKey);
                      }
                    } else {
                      next.remove(currentWeekKey);
                    }
                    await controller.savePreferences(
                      prefs.copyWith(streakFreezes: next),
                    );
                    setSheetState(() {});
                  },
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showCustomizeHomeSheet() async {
    var configs = _homeCardConfigs();
    String labelFor(String id) => switch (id) {
      'body_weight' => 'Body weight',
      'body_measurements' => 'Body measurements',
      'streak' => 'Streak',
      _ => id,
    };

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final theme = Theme.of(context);
          return SafeArea(
            top: false,
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        'Customize · Home',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      FilledButton(
                        onPressed: () async {
                          await _saveHomeCardConfigs(configs);
                          if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                        },
                        child: const Text('Done'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  ...configs.asMap().entries.map((entry) {
                    final idx = entry.key;
                    final item = entry.value;
                    return Card(
                      margin: const EdgeInsets.only(bottom: 10),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 10, 8, 12),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: <Widget>[
                            Row(
                              children: <Widget>[
                                Expanded(
                                  child: Text(
                                    labelFor(item.id),
                                    style: theme.textTheme.titleMedium
                                        ?.copyWith(fontWeight: FontWeight.w600),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                IconButton(
                                  tooltip: 'Move up',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.arrow_upward,
                                    size: 18,
                                  ),
                                  onPressed: idx > 0
                                      ? () {
                                          setSheetState(() {
                                            final moved = configs.removeAt(idx);
                                            configs.insert(idx - 1, moved);
                                          });
                                        }
                                      : null,
                                ),
                                IconButton(
                                  tooltip: 'Move down',
                                  visualDensity: VisualDensity.compact,
                                  icon: const Icon(
                                    Icons.arrow_downward,
                                    size: 18,
                                  ),
                                  onPressed: idx < configs.length - 1
                                      ? () {
                                          setSheetState(() {
                                            final moved = configs.removeAt(idx);
                                            configs.insert(idx + 1, moved);
                                          });
                                        }
                                      : null,
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Padding(
                              padding: const EdgeInsets.only(right: 8),
                              child: SegmentedButton<String>(
                                showSelectedIcon: false,
                                style: const ButtonStyle(
                                  visualDensity: VisualDensity.compact,
                                ),
                                segments: const <ButtonSegment<String>>[
                                  ButtonSegment<String>(
                                    value: 'shown',
                                    label: Text('Show'),
                                  ),
                                  ButtonSegment<String>(
                                    value: 'collapsed',
                                    label: Text('Compact'),
                                  ),
                                  ButtonSegment<String>(
                                    value: 'hidden',
                                    label: Text('Hide'),
                                  ),
                                ],
                                selected: <String>{item.state},
                                onSelectionChanged: (sel) {
                                  setSheetState(() {
                                    configs[idx] = (
                                      id: item.id,
                                      state: sel.first,
                                    );
                                  });
                                },
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  }),
                ],
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _buildBodyWeightCard(BuildContext context, {required bool collapsed}) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final prefs = controller.preferences;
    final usePounds = prefs.usePounds;
    final unit = prefs.weightUnit;
    final latestWeighIn = controller.weighIns.isNotEmpty
        ? controller.weighIns.first
        : null;
    final prevWeighIn = controller.weighIns.length > 1
        ? controller.weighIns[1]
        : null;
    final latestDisplay = latestWeighIn != null
        ? kgToDisplayWeight(latestWeighIn.weightKg, usePounds)
        : null;
    final prevDisplay = prevWeighIn != null
        ? kgToDisplayWeight(prevWeighIn.weightKg, usePounds)
        : null;
    final weightDelta = (latestDisplay != null && prevDisplay != null)
        ? latestDisplay - prevDisplay
        : null;
    final goalDisplay = prefs.goalWeightKg != null
        ? kgToDisplayWeight(prefs.goalWeightKg!, usePounds)
        : null;
    final chartValues = controller.weighIns.reversed
        .map((w) => kgToDisplayWeight(w.weightKg, usePounds))
        .toList();
    final storedRateKg = (prefs.liveWidgetConfig['weeklyWeightRateKg'] as num?)
        ?.toDouble();
    final rateDisplay = storedRateKg != null
        ? kgToDisplayWeight(storedRateKg, usePounds)
        : null;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 16,
                  backgroundColor: colorScheme.secondaryContainer,
                  foregroundColor: colorScheme.onSecondaryContainer,
                  child: const Icon(Icons.monitor_weight_outlined, size: 18),
                ),
                const SizedBox(width: 10),
                Text('Body weight', style: theme.textTheme.titleMedium),
                const Spacer(),
                TextButton.icon(
                  onPressed: () =>
                      showLogBodyWeightSheet(context, controller: controller),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Log'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.baseline,
                  textBaseline: TextBaseline.alphabetic,
                  children: <Widget>[
                    Text(
                      latestDisplay != null
                          ? '${latestDisplay.toStringAsFixed(1)} $unit'
                          : '— $unit',
                      style: theme.textTheme.headlineMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    if (weightDelta != null &&
                        weightDelta.abs() >= 0.05) ...<Widget>[
                      const SizedBox(width: 8),
                      Text(
                        '${weightDelta < 0 ? '▼' : '▲'} ${weightDelta.abs().toStringAsFixed(1)}',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: weightDelta <= 0
                              ? colorScheme.primary
                              : colorScheme.tertiary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ],
                ),
                if (latestWeighIn != null)
                  Text(
                    latestWeighIn.date,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            if (!collapsed) ...<Widget>[
              if (goalDisplay != null && latestDisplay != null) ...<Widget>[
                const SizedBox(height: 4),
                Text(
                  'Goal ${goalDisplay.toStringAsFixed(1)} $unit • '
                  '${(latestDisplay - goalDisplay).abs().toStringAsFixed(1)} $unit to go',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.tertiary,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              OpenGymLineChart(values: chartValues, goalValue: goalDisplay),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 4,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: <Widget>[
                  ActionChip(
                    avatar: const Icon(Icons.flag_outlined, size: 16),
                    label: Text(
                      goalDisplay != null
                          ? '${goalDisplay.toStringAsFixed(1)} $unit'
                          : 'Set goal',
                    ),
                    onPressed: () =>
                        showTargetWeightDialog(context, controller: controller),
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.speed_outlined, size: 16),
                    label: Text(
                      rateDisplay != null
                          ? '${rateDisplay > 0 ? '+' : ''}${rateDisplay.toStringAsFixed(2)} $unit/wk'
                          : 'Weekly rate',
                    ),
                    onPressed: () =>
                        showWeeklyRateDialog(context, controller: controller),
                  ),
                  TextButton(
                    onPressed: () =>
                        showAllWeighInsModal(context, controller: controller),
                    child: const Text('All weigh-ins >'),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildBodyMeasurementsCard(
    BuildContext context, {
    required bool collapsed,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final measurements = controller.measurements;

    List<double> seriesFor(double? Function(BodyMeasurement m) pick) {
      return measurements.reversed.map(pick).whereType<double>().toList();
    }

    final neckVals = seriesFor(
      (m) => ExtendedBodyMetrics.fromMeasurement(m).neckCm,
    );
    final shouldersVals = seriesFor(
      (m) => ExtendedBodyMetrics.fromMeasurement(m).shouldersCm,
    );
    final chestVals = seriesFor((m) => m.chestCm);
    final waistVals = seriesFor((m) => m.waistCm);

    void openMeasurements() {
      Navigator.of(context).push<void>(
        MaterialPageRoute<void>(
          builder: (_) => Scaffold(
            appBar: AppBar(title: const Text('Body & Weigh-ins')),
            body: MeasurementsScreen(controller: controller),
          ),
        ),
      );
    }

    Widget cell(String label, List<double> values) {
      final latest = values.isNotEmpty ? values.last : null;
      final prev = values.length > 1 ? values[values.length - 2] : null;
      final delta = (latest != null && prev != null) ? latest - prev : null;

      return InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: openMeasurements,
        child: Container(
          padding: const EdgeInsets.all(10),
          decoration: BoxDecoration(
            color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
            borderRadius: BorderRadius.circular(12),
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                label,
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 2),
              Row(
                children: <Widget>[
                  Text(
                    latest != null ? '${latest.toStringAsFixed(1)} cm' : '—',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  if (delta != null && delta.abs() >= 0.05) ...<Widget>[
                    const SizedBox(width: 4),
                    Text(
                      '${delta > 0 ? '+' : ''}${delta.toStringAsFixed(1)}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.primary,
                      ),
                    ),
                  ],
                ],
              ),
              const SizedBox(height: 6),
              SizedBox(
                height: 26,
                width: double.infinity,
                child: _MiniSparkline(
                  values: values,
                  color: colorScheme.primary,
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Row(
              children: <Widget>[
                CircleAvatar(
                  radius: 16,
                  backgroundColor: colorScheme.secondaryContainer,
                  foregroundColor: colorScheme.onSecondaryContainer,
                  child: const Icon(Icons.straighten, size: 18),
                ),
                const SizedBox(width: 10),
                Text('Body measurements', style: theme.textTheme.titleMedium),
                const Spacer(),
                TextButton(
                  onPressed: openMeasurements,
                  child: const Text('All >'),
                ),
              ],
            ),
            if (!collapsed) ...<Widget>[
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(child: cell('Neck', neckVals)),
                  const SizedBox(width: 8),
                  Expanded(child: cell('Shoulders', shouldersVals)),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: <Widget>[
                  Expanded(child: cell('Chest', chestVals)),
                  const SizedBox(width: 8),
                  Expanded(child: cell('Waist', waistVals)),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildStreakCard(
    BuildContext context, {
    required bool collapsed,
    required int thisWeekCount,
    required int weeklyTarget,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final streak = controller.weeklyStreak;
    final freezeCount = controller.preferences.streakFreezes.length;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Row(
          children: <Widget>[
            CircleAvatar(
              backgroundColor: colorScheme.primaryContainer,
              foregroundColor: colorScheme.onPrimaryContainer,
              child: const Icon(Icons.local_fire_department_outlined),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    '${streak.currentWeeks} week streak',
                    style: theme.textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (!collapsed)
                    Text(
                      '$thisWeekCount / $weeklyTarget this week • '
                      '$freezeCount Streak freezes • Best ${streak.longestWeeks}w',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                ],
              ),
            ),
            TextButton.icon(
              onPressed: _showStreakCalendarModal,
              icon: const Icon(Icons.calendar_month_outlined, size: 18),
              label: const Text('Calendar'),
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final prefs = controller.preferences;
    final upNext = controller.todaysScheduledTemplate();
    final totalInLoop = controller.totalRoutinesInLoop > 0
        ? controller.totalRoutinesInLoop
        : controller.templates.length;
    final doneThisRound = controller.totalRoutinesInLoop > 0
        ? controller.completedInCurrentRound
        : (totalInLoop > 0 ? prefs.rotationIndex % totalInLoop : 0);
    final lastWorkout = controller.history.isNotEmpty
        ? controller.history.first
        : null;

    final now = DateTime.now();
    final weekStart = OpenGymAnalyticsService.startOfWeek(
      now,
      weekStartsOn: prefs.weekStartsOn,
    ).add(Duration(days: _weekOffset * 7));
    final currentWeekStart = OpenGymAnalyticsService.startOfWeek(
      now,
      weekStartsOn: prefs.weekStartsOn,
    );
    final loggedDays = controller.history
        .map((w) => DateTime.tryParse(w.startedAt)?.toLocal())
        .whereType<DateTime>()
        .map(_isoDate)
        .toSet();

    int plannedDaysInWeek = 0;
    int completedPlannedInWeek = 0;
    for (var i = 0; i < 7; i++) {
      final d = currentWeekStart.add(Duration(days: i));
      final dateIso = _isoDate(d);
      final override = prefs.dayOverrides[dateIso];
      final isPlanned = override == 'rest'
          ? false
          : (override != null ||
                controller.routinesForWeekday(d.weekday).isNotEmpty);
      if (isPlanned) {
        plannedDaysInWeek++;
        if (loggedDays.contains(dateIso)) {
          completedPlannedInWeek++;
        }
      }
    }

    final thisWeekCount = List<int>.generate(7, (i) {
      final d = currentWeekStart.add(Duration(days: i));
      return loggedDays.contains(_isoDate(d)) ? 1 : 0;
    }).fold<int>(0, (a, b) => a + b);

    final weeklyTarget = prefs.trainingMode == 'fixed_week'
        ? (plannedDaysInWeek > 0 ? plannedDaysInWeek : 3)
        : (totalInLoop > 0 ? totalInLoop : 3);
    final leftThisWeek =
        (weeklyTarget -
                (prefs.trainingMode == 'fixed_week'
                    ? completedPlannedInWeek
                    : thisWeekCount))
            .clamp(0, weeklyTarget);

    final todayBodyParts = upNext != null
        ? <String, int>{for (final e in upNext.entries) e.bodyPart: 4}
        : const <String, int>{};

    final cardConfigs = _homeCardConfigs();

    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        24 + MediaQuery.paddingOf(context).bottom,
      ),
      children: <Widget>[
        Row(
          children: <Widget>[
            IconButton(
              tooltip: 'Back to Health Keepr',
              icon: const Icon(Icons.arrow_back),
              onPressed: widget.onExitModule,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    OpenGymStrings.moduleName,
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    _formattedToday(),
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            IconButton(
              tooltip: 'Customize Home',
              icon: const Icon(Icons.tune_outlined),
              onPressed: _showCustomizeHomeSheet,
            ),
            IconButton.filledTonal(
              tooltip: 'Settings & Server',
              icon: const Icon(Icons.settings_outlined),
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => OpenGymSettingsScreen(controller: controller),
                ),
              ),
            ),
          ],
        ),
        const SizedBox(height: 16),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Text(
                      prefs.trainingMode == 'fixed_week'
                          ? 'This week'
                          : 'Rotation',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const Spacer(),
                    if (prefs.trainingMode == 'fixed_week') ...<Widget>[
                      if (_weekOffset != 0)
                        TextButton(
                          style: TextButton.styleFrom(
                            visualDensity: VisualDensity.compact,
                          ),
                          onPressed: () => setState(() => _weekOffset = 0),
                          child: const Text('Today'),
                        ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.chevron_left, size: 20),
                        onPressed: () => setState(() => _weekOffset--),
                      ),
                      IconButton(
                        visualDensity: VisualDensity.compact,
                        icon: const Icon(Icons.chevron_right, size: 20),
                        onPressed: () => setState(() => _weekOffset++),
                      ),
                    ] else
                      Text(
                        '$doneThisRound of $totalInLoop done this round',
                        style: theme.textTheme.labelMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                  ],
                ),
                Text(
                  '$leftThisWeek of $weeklyTarget left this week',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                if (prefs.trainingMode == 'fixed_week') ...<Widget>[
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List<Widget>.generate(7, (i) {
                      final day = weekStart.add(Duration(days: i));
                      const shortDays = <String>[
                        'Mon',
                        'Tue',
                        'Wed',
                        'Thu',
                        'Fri',
                        'Sat',
                        'Sun',
                      ];
                      final dateIso = _isoDate(day);
                      final isToday = dateIso == _isoDate(now);
                      final done = loggedDays.contains(dateIso);
                      final override = prefs.dayOverrides[dateIso];
                      final planned = override == 'rest'
                          ? false
                          : (override != null ||
                                controller
                                    .routinesForWeekday(day.weekday)
                                    .isNotEmpty);
                      return InkWell(
                        borderRadius: BorderRadius.circular(12),
                        onTap: () => _showDayRescheduleSheet(day),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 2,
                          ),
                          child: Column(
                            children: <Widget>[
                              Text(
                                shortDays[day.weekday - 1],
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: isToday
                                      ? colorScheme.primary
                                      : colorScheme.onSurfaceVariant,
                                  fontWeight: isToday
                                      ? FontWeight.w700
                                      : FontWeight.w500,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                width: 32,
                                height: 32,
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: isToday
                                      ? colorScheme.primaryContainer
                                      : Colors.transparent,
                                  shape: BoxShape.circle,
                                ),
                                child: Text(
                                  '${day.day}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    fontWeight: isToday
                                        ? FontWeight.w700
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 4),
                              Container(
                                width: 6,
                                height: 6,
                                decoration: BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: done
                                      ? colorScheme.primary
                                      : (planned
                                            ? colorScheme.tertiary
                                            : Colors.transparent),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ),
                ],
                const SizedBox(height: 12),
                if (upNext != null)
                  Row(
                    children: <Widget>[
                      RoutineGlyphBadge(iconKey: upNext.iconKey, size: 36),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Today • Up next',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            Text(
                              upNext.name,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (todayBodyParts.isNotEmpty) ...<Widget>[
                        SizedBox(
                          width: 72,
                          child: BodyMapWidget(
                            weeklySetsByBodyPart: todayBodyParts,
                            compact: true,
                            showHeader: false,
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      FilledButton.tonal(
                        onPressed: () => widget.onStartTemplate(upNext),
                        child: const Text('Start'),
                      ),
                    ],
                  )
                else
                  Text(
                    'Rest day scheduled for today',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                if (lastWorkout != null) ...<Widget>[
                  const SizedBox(height: 10),
                  Card.filled(
                    child: ListTile(
                      leading: Icon(
                        Icons.check_circle_outline,
                        color: colorScheme.primary,
                      ),
                      title: Text(lastWorkout.title),
                      subtitle: const Text('Latest completed session'),
                      trailing: const Chip(
                        label: Text('Done'),
                        visualDensity: VisualDensity.compact,
                      ),
                    ),
                  ),
                ],
                const SizedBox(height: 8),
                Center(
                  child: TextButton.icon(
                    onPressed: widget.onChooseWorkout,
                    icon: const Icon(Icons.swap_horiz),
                    label: const Text('Choose a different workout'),
                  ),
                ),
              ],
            ),
          ),
        ),
        if (controller.shouldSuggestDeload) ...<Widget>[
          const SizedBox(height: 16),
          Card(
            color: colorScheme.secondaryContainer,
            child: ListTile(
              leading: Icon(
                Icons.self_improvement_outlined,
                color: colorScheme.onSecondaryContainer,
              ),
              title: Text(
                'Deload week suggested',
                style: TextStyle(color: colorScheme.onSecondaryContainer),
              ),
              subtitle: Text(
                "You've trained ${controller.weeklyStreak.currentWeeks} weeks in a row (cadence: every ${controller.preferences.deloadWeeks} wks). Consider a lighter recovery week.",
                style: TextStyle(color: colorScheme.onSecondaryContainer),
              ),
            ),
          ),
        ],
        for (final card in cardConfigs)
          if (card.state != 'hidden' &&
              (card.id != 'body_weight' ||
                  controller.isModuleEnabled('body_tracking')) &&
              (card.id != 'body_measurements' ||
                  controller.isModuleEnabled('measurements'))) ...<Widget>[
            const SizedBox(height: 16),
            switch (card.id) {
              'body_weight' => _buildBodyWeightCard(
                context,
                collapsed: card.state == 'collapsed',
              ),
              'body_measurements' => _buildBodyMeasurementsCard(
                context,
                collapsed: card.state == 'collapsed',
              ),
              'streak' => _buildStreakCard(
                context,
                collapsed: card.state == 'collapsed',
                thisWeekCount: thisWeekCount,
                weeklyTarget: weeklyTarget,
              ),
              _ => const SizedBox.shrink(),
            },
          ],
      ],
    );
  }
}

class _MiniSparkline extends StatelessWidget {
  const _MiniSparkline({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  Widget build(BuildContext context) {
    if (values.length < 2) {
      return Align(
        alignment: Alignment.centerLeft,
        child: Container(
          height: 2,
          width: 28,
          color: color.withValues(alpha: 0.35),
        ),
      );
    }
    return CustomPaint(
      painter: _MiniSparklinePainter(values: values, color: color),
    );
  }
}

class _MiniSparklinePainter extends CustomPainter {
  _MiniSparklinePainter({required this.values, required this.color});

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final minV = values.reduce((a, b) => a < b ? a : b);
    final maxV = values.reduce((a, b) => a > b ? a : b);
    final span = (maxV - minV).abs() < 0.01 ? 1.0 : (maxV - minV);
    final path = Path();
    for (var i = 0; i < values.length; i++) {
      final x = (i / (values.length - 1)) * size.width;
      final y = size.height - ((values[i] - minV) / span) * size.height;
      if (i == 0) {
        path.moveTo(x, y);
      } else {
        path.lineTo(x, y);
      }
    }
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;
    canvas.drawPath(path, paint);
  }

  @override
  bool shouldRepaint(covariant _MiniSparklinePainter old) =>
      old.values != values || old.color != color;
}
