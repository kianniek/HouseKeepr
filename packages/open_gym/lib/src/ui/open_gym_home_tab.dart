part of 'open_gym_dashboard_screen.dart';

class _HomeTab extends StatelessWidget {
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

  Future<void> _quickLogWeight(BuildContext context) async {
    final ctrl = TextEditingController();
    final w = await showDialog<double>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Log Body Weight'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Weight (${controller.preferences.weightUnit})',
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
              final parsed = double.tryParse(ctrl.text.replaceAll(',', '.'));
              if (parsed != null && parsed > 0) {
                Navigator.of(dialogCtx).pop(parsed);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (w != null) {
      final now = DateTime.now();
      final date =
          '${now.year}-${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final weightKg = controller.preferences.usePounds ? w * 0.45359237 : w;
      await controller.saveWeighIn(
        WeighIn.create(date: date, weightKg: weightKg),
      );
    }
  }

  Future<void> _editGoalWeight(BuildContext context) async {
    final ctrl = TextEditingController(
      text: controller.preferences.goalWeightKg?.toStringAsFixed(1) ?? '',
    );
    final goal = await showDialog<double?>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Goal Weight'),
        content: TextField(
          controller: ctrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: 'Goal (${controller.preferences.weightUnit})',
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
              final parsed = double.tryParse(ctrl.text.replaceAll(',', '.'));
              Navigator.of(dialogCtx).pop(parsed);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (goal != null && goal > 0) {
      await controller.savePreferences(
        controller.preferences.copyWith(goalWeightKg: goal),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final upNext = controller.todaysScheduledTemplate();
    final totalInLoop = controller.totalRoutinesInLoop > 0
        ? controller.totalRoutinesInLoop
        : controller.templates.length;
    final doneThisRound = controller.totalRoutinesInLoop > 0
        ? controller.completedInCurrentRound
        : (totalInLoop > 0
              ? controller.preferences.rotationIndex % totalInLoop
              : 0);
    final latestWeighIn = controller.weighIns.isNotEmpty
        ? controller.weighIns.first
        : null;
    final prevWeighIn = controller.weighIns.length > 1
        ? controller.weighIns[1]
        : null;
    final weightDelta = (latestWeighIn != null && prevWeighIn != null)
        ? latestWeighIn.weightKg - prevWeighIn.weightKg
        : null;
    final unit = controller.preferences.weightUnit;
    final goal = controller.preferences.goalWeightKg;
    final chartValues = controller.weighIns.reversed
        .map((w) => w.weightKg)
        .toList();
    final lastWorkout = controller.history.isNotEmpty
        ? controller.history.first
        : null;
    final streak = controller.weeklyStreak;

    final now = DateTime.now();
    final monday = now.subtract(Duration(days: now.weekday - 1));
    final loggedDays = controller.history
        .map((w) => DateTime.tryParse(w.startedAt)?.toLocal())
        .whereType<DateTime>()
        .map((dt) => '${dt.year}-${dt.month}-${dt.day}')
        .toSet();
    final thisWeekCount = List<int>.generate(7, (i) {
      final d = monday.add(Duration(days: i));
      return loggedDays.contains('${d.year}-${d.month}-${d.day}') ? 1 : 0;
    }).fold<int>(0, (a, b) => a + b);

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
              tooltip: 'Back to HealthKeepr',
              icon: const Icon(Icons.arrow_back),
              onPressed: onExitModule,
            ),
            const SizedBox(width: 4),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'OpenGym',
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
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    Text(
                      controller.preferences.trainingMode == 'fixed_week'
                          ? 'This week'
                          : 'Rotation',
                      style: theme.textTheme.labelLarge?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    Text(
                      controller.preferences.trainingMode == 'fixed_week'
                          ? '$thisWeekCount workouts this week'
                          : '$doneThisRound of $totalInLoop done this round',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
                if (controller.preferences.trainingMode ==
                    'fixed_week') ...<Widget>[
                  const SizedBox(height: 12),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: List<Widget>.generate(7, (i) {
                      final day = monday.add(Duration(days: i));
                      const shortDays = <String>[
                        'Mon',
                        'Tue',
                        'Wed',
                        'Thu',
                        'Fri',
                        'Sat',
                        'Sun',
                      ];
                      final isToday = i == now.weekday - 1;
                      final done = loggedDays.contains(
                        '${day.year}-${day.month}-${day.day}',
                      );
                      final planned = controller
                          .routinesForWeekday(i + 1)
                          .isNotEmpty;
                      return Column(
                        children: <Widget>[
                          Text(
                            shortDays[i],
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
                      );
                    }),
                  ),
                ],
                const SizedBox(height: 10),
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
                      FilledButton.tonal(
                        onPressed: () => onStartTemplate(upNext),
                        child: const Text('Train'),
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
                    onPressed: onChooseWorkout,
                    icon: const Icon(Icons.swap_horiz),
                    label: const Text('Choose a different workout'),
                  ),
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
                Row(
                  children: <Widget>[
                    CircleAvatar(
                      radius: 16,
                      backgroundColor: colorScheme.secondaryContainer,
                      foregroundColor: colorScheme.onSecondaryContainer,
                      child: const Icon(
                        Icons.monitor_weight_outlined,
                        size: 18,
                      ),
                    ),
                    const SizedBox(width: 10),
                    Text('Body weight', style: theme.textTheme.titleMedium),
                    const Spacer(),
                    TextButton.icon(
                      onPressed: () => _quickLogWeight(context),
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
                          latestWeighIn != null
                              ? '${latestWeighIn.weightKg.toStringAsFixed(1)} $unit'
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
                if (goal != null && latestWeighIn != null) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    'Goal ${goal.toStringAsFixed(0)} $unit • '
                    '${(latestWeighIn.weightKg - goal).abs().toStringAsFixed(1)} $unit to go',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.tertiary,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                OpenGymLineChart(values: chartValues, goalValue: goal),
                const SizedBox(height: 4),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: <Widget>[
                    ActionChip(
                      avatar: const Icon(Icons.flag_outlined, size: 16),
                      label: Text(
                        goal != null
                            ? '${goal.toStringAsFixed(0)} $unit'
                            : 'Set goal',
                      ),
                      onPressed: () => _editGoalWeight(context),
                    ),
                    TextButton(
                      onPressed: () => Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => Scaffold(
                            appBar: AppBar(
                              title: const Text('Body & Weigh-ins'),
                            ),
                            body: MeasurementsScreen(controller: controller),
                          ),
                        ),
                      ),
                      child: const Text('All weigh-ins >'),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        Card(
          child: ListTile(
            leading: CircleAvatar(
              backgroundColor: colorScheme.primaryContainer,
              foregroundColor: colorScheme.onPrimaryContainer,
              child: const Icon(Icons.local_fire_department_outlined),
            ),
            title: Text(
              '${streak.currentWeeks} week streak',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            subtitle: Text(
              '${controller.history.length} workouts total • Best ${streak.longestWeeks}w',
            ),
          ),
        ),
      ],
    );
  }
}
