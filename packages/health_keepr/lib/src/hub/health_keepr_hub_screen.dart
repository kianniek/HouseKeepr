import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../challenges/challenge_launcher.dart';
import '../contracts/health_data_store.dart';
import '../food_tracker/food_tracker_launcher.dart';
import '../food_tracker/food_tracker_strings.dart';
import '../food_tracker/ml/food_classifier.dart';
import '../food_tracker/storage/food_tracker_repository.dart';
import '../food_tracker/sync/nutrition_health_connect_gateway.dart';
import '../registry/health_mini_app.dart';
import '../registry/open_gym_launcher.dart';
import '../storage/local_health_data_store.dart';

/// Live glanceable metrics shown on the hub's Today strip and module cards.
class _HubStats {
  const _HubStats({
    this.activeWorkoutTitle,
    this.workoutsThisWeek = 0,
    this.totalWorkouts = 0,
    this.totalWeighIns = 0,
    this.todayKcal = 0,
    this.dailyKcalGoal = FoodTrackerRepository.defaultDailyKcalGoal,
    this.todayMealCount = 0,
    this.totalMealCount = 0,
  });

  final String? activeWorkoutTitle;
  final int workoutsThisWeek;
  final int totalWorkouts;
  final int totalWeighIns;
  final double todayKcal;
  final double dailyKcalGoal;
  final int todayMealCount;
  final int totalMealCount;

  bool get hasActiveWorkout =>
      activeWorkoutTitle != null && activeWorkoutTitle!.isNotEmpty;

  String gymStorageSummary() {
    final parts = <String>[
      if (totalWorkouts > 0)
        '$totalWorkouts ${totalWorkouts == 1 ? 'workout' : 'workouts'}',
      if (totalWeighIns > 0)
        '$totalWeighIns ${totalWeighIns == 1 ? 'weigh-in' : 'weigh-ins'}',
    ];
    return parts.isEmpty ? 'No local data yet' : parts.join(' · ');
  }

  String foodStorageSummary() {
    if (totalMealCount == 0) return 'No local data yet';
    return '$totalMealCount ${totalMealCount == 1 ? 'meal' : 'meals'} logged';
  }
}

/// Umbrella hub screen listing all HealthKeepr on-demand modules with live
/// glanceable Today metrics, full-width horizontal cards, and a dedicated
/// Privacy & Storage sheet.
///
/// Inherits all colors and typography from the host app's [Theme.of(context)].
class HealthKeeprHubScreen extends StatefulWidget {
  const HealthKeeprHubScreen({
    super.key,
    this.store,
    this.modules,
    this.foodPlateCropper,
    this.foodClassifier,
    this.foodImagePicker,
    this.nutritionHealthConnectGateway,
  });

  /// Optional custom [HealthDataStore]. Defaults to a lazily initialized
  /// [LocalHealthDataStore] backed by on-device SQLite.
  final HealthDataStore? store;

  /// Optional override of registered mini-apps (useful for testing).
  final List<HealthMiniApp>? modules;

  /// Optional plate cropper callback forwarded to Food Trackr.
  final FoodPlateCropper? foodPlateCropper;

  /// Optional food classifier override forwarded to Food Trackr.
  final FoodClassifier? foodClassifier;

  /// Optional image picker callback forwarded to Food Trackr.
  final FoodImageSourcePicker? foodImagePicker;

  /// Optional Health Connect nutrition gateway forwarded to Food Trackr.
  final NutritionHealthConnectGateway? nutritionHealthConnectGateway;

  @override
  State<HealthKeeprHubScreen> createState() => _HealthKeeprHubScreenState();
}

class _HealthKeeprHubScreenState extends State<HealthKeeprHubScreen> {
  static const String _openGymModuleId = 'open_gym';
  static const String _foodModuleId = FoodTrackerRepository.moduleId;

  late final HealthDataStore _store;
  late final bool _ownsStore;
  _HubStats _stats = const _HubStats();
  bool _loadingStats = true;

  @override
  void initState() {
    super.initState();
    _ownsStore = widget.store == null;
    _store = widget.store ?? LocalHealthDataStore();
    unawaited(_loadStats());
  }

  @override
  void dispose() {
    if (_ownsStore) {
      _store.close();
    }
    super.dispose();
  }

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  List<HealthMiniApp> _buildModules() {
    if (widget.modules != null) {
      return widget.modules!;
    }
    return <HealthMiniApp>[
      OpenGymLauncher.descriptor(),
      ChallengeLauncher.descriptor(),
      if (_isAndroid)
        FoodTrackerLauncher.descriptor(
          cropper: widget.foodPlateCropper,
          classifier: widget.foodClassifier,
          imagePicker: widget.foodImagePicker,
          healthConnectGateway: widget.nutritionHealthConnectGateway,
        ),
    ];
  }

  Future<void> _loadStats() async {
    String? activeWorkoutTitle;
    var workoutsThisWeek = 0;
    var totalWorkouts = 0;
    var totalWeighIns = 0;
    var todayKcal = 0.0;
    var dailyGoal = FoodTrackerRepository.defaultDailyKcalGoal;
    var todayMealCount = 0;
    var totalMealCount = 0;

    final now = DateTime.now();
    final weekStart = DateTime(
      now.year,
      now.month,
      now.day,
    ).subtract(Duration(days: now.weekday - 1));

    try {
      final results = await Future.wait<List<Map<String, dynamic>>>(
        <Future<List<Map<String, dynamic>>>>[
          _store.readCollection(_openGymModuleId, 'workouts'),
          _store.readCollection(_openGymModuleId, 'weigh_ins'),
          _store.readCollection(_openGymModuleId, 'active_session'),
        ],
      );
      final workouts = results[0];
      totalWorkouts = workouts.length;
      totalWeighIns = results[1].length;
      for (final w in workouts) {
        final rawDate = (w['completedAt'] ?? w['startedAt']) as String?;
        final parsed = rawDate != null
            ? DateTime.tryParse(rawDate)?.toLocal()
            : null;
        if (parsed != null && !parsed.isBefore(weekStart)) {
          workoutsThisWeek++;
        }
      }
      final activeRecords = results[2];
      if (activeRecords.isNotEmpty) {
        final active = activeRecords.first;
        final title = active['title'] as String?;
        if (title != null && title.trim().isNotEmpty) {
          activeWorkoutTitle = title.trim();
        } else {
          activeWorkoutTitle = 'Active workout';
        }
      }
    } catch (_) {
      // Keep zero defaults if store is empty or unavailable.
    }

    try {
      final foodRepo = FoodTrackerRepository(_store);
      final targets = await foodRepo.loadNutritionTargets();
      dailyGoal = targets.dailyKcalGoal;
      final meals = await foodRepo.loadMealLogs();
      totalMealCount = meals.length;
      for (final meal in meals) {
        if (meal.isOnLocalDate(now)) {
          todayMealCount++;
          todayKcal += meal.kcal;
        }
      }
    } catch (_) {
      // Keep zero defaults if store is empty or unavailable.
    }

    if (!mounted) return;
    setState(() {
      _stats = _HubStats(
        activeWorkoutTitle: activeWorkoutTitle,
        workoutsThisWeek: workoutsThisWeek,
        totalWorkouts: totalWorkouts,
        totalWeighIns: totalWeighIns,
        todayKcal: todayKcal,
        dailyKcalGoal: dailyGoal,
        todayMealCount: todayMealCount,
        totalMealCount: totalMealCount,
      );
      _loadingStats = false;
    });
  }

  Future<void> _launchModule(HealthMiniApp module) async {
    await module.onLaunch(context, _store);
    if (mounted) {
      unawaited(_loadStats());
    }
  }

  String _storageSummaryFor(HealthMiniApp module) {
    return switch (module.id) {
      _openGymModuleId => _stats.gymStorageSummary(),
      _foodModuleId => _stats.foodStorageSummary(),
      _ => 'Stored locally on device',
    };
  }

  Future<void> _confirmClearModuleData(HealthMiniApp module) async {
    final summary = _storageSummaryFor(module);
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: Text('Clear ${module.title} data?'),
        content: Text(
          'This removes all local data stored on this device for '
          '${module.title} ($summary). Your HouseKeepr household data will '
          'not be affected.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            child: const Text('Clear data'),
          ),
        ],
      ),
    );

    if (confirmed != true) return;
    await _store.clearModuleData(module.id);
    if (!mounted) return;
    await _loadStats();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('Cleared local data for ${module.title}.')),
    );
  }

  Future<void> _showPrivacyStorageSheet(List<HealthMiniApp> modules) async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetCtx) {
        final theme = Theme.of(sheetCtx);
        final colorScheme = theme.colorScheme;
        return SafeArea(
          top: false,
          child: SingleChildScrollView(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Icon(
                        Icons.shield_outlined,
                        color: colorScheme.onPrimaryContainer,
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Privacy & Storage',
                            style: theme.textTheme.titleLarge?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'On-device only · Separate from household sync',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 16),
                Text(
                  'Your health logs stay strictly on this device and are never '
                  'uploaded to your HouseKeepr household.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 16),
                ...modules.map(
                  (m) => Card(
                    elevation: 0,
                    color: colorScheme.surfaceContainerHighest,
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      title: Text(
                        m.title,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      subtitle: Text(_storageSummaryFor(m)),
                      trailing: TextButton(
                        onPressed: () {
                          Navigator.of(sheetCtx).pop();
                          unawaited(_confirmClearModuleData(m));
                        },
                        child: Text(
                          'Clear',
                          style: TextStyle(color: colorScheme.error),
                        ),
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  String _liveSubtitleFor(HealthMiniApp module) {
    if (_loadingStats) return module.subtitle;
    if (module.id == _openGymModuleId) {
      if (_stats.hasActiveWorkout) {
        return 'In progress · ${_stats.activeWorkoutTitle}';
      }
      if (_stats.workoutsThisWeek > 0) {
        final w = _stats.workoutsThisWeek;
        return '$w ${w == 1 ? 'workout' : 'workouts'} this week';
      }
      return module.subtitle;
    }
    if (module.id == _foodModuleId) {
      if (_stats.todayMealCount > 0) {
        final logged = _stats.todayKcal.round();
        final goal = _stats.dailyKcalGoal.round();
        return '$logged / $goal kcal today';
      }
      return module.subtitle;
    }
    return module.subtitle;
  }

  String _actionLabelFor(HealthMiniApp module) {
    if (!module.isInstalled) return 'Get';
    if (module.id == _openGymModuleId && _stats.hasActiveWorkout) {
      return 'Resume';
    }
    if (module.id == _foodModuleId) return '+ Log';
    return 'Open';
  }

  (Color bg, Color fg) _badgeColorsFor(
    HealthMiniApp module,
    ColorScheme colorScheme,
  ) {
    return switch (module.id) {
      _openGymModuleId => (
        colorScheme.primaryContainer,
        colorScheme.onPrimaryContainer,
      ),
      _foodModuleId => (
        colorScheme.tertiaryContainer,
        colorScheme.onTertiaryContainer,
      ),
      _ => (colorScheme.secondaryContainer, colorScheme.onSecondaryContainer),
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final modules = _buildModules();
    final hasGym = modules.any((m) => m.id == _openGymModuleId);
    final hasFood = modules.any((m) => m.id == _foodModuleId);
    final showTodayStrip = hasGym || hasFood;

    return Scaffold(
      appBar: AppBar(
        titleSpacing: 0,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text('Health Keepr'),
            Text(
              'Private · On-device',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        actions: <Widget>[
          IconButton(
            tooltip: 'Privacy & storage',
            icon: const Icon(Icons.shield_outlined),
            onPressed: () => _showPrivacyStorageSheet(modules),
          ),
        ],
      ),
      body: LayoutBuilder(
        builder: (context, constraints) {
          final isWide = constraints.maxWidth >= 720;
          return ListView(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
            children: <Widget>[
              if (showTodayStrip) ...<Widget>[
                _SectionLabel(text: 'TODAY'),
                const SizedBox(height: 8),
                _TodaySummaryStrip(
                  stats: _stats,
                  loading: _loadingStats,
                  showGym: hasGym,
                  showFood: hasFood,
                  onTapGym: hasGym
                      ? () => _launchModule(
                          modules.firstWhere((m) => m.id == _openGymModuleId),
                        )
                      : null,
                  onTapFood: hasFood
                      ? () => _launchModule(
                          modules.firstWhere((m) => m.id == _foodModuleId),
                        )
                      : null,
                ),
                const SizedBox(height: 24),
              ],
              _SectionLabel(text: 'YOUR MODULES'),
              const SizedBox(height: 8),
              if (isWide && modules.length > 1)
                GridView.builder(
                  shrinkWrap: true,
                  physics: const NeverScrollableScrollPhysics(),
                  itemCount: modules.length,
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    mainAxisSpacing: 12,
                    crossAxisSpacing: 12,
                    mainAxisExtent: 132,
                  ),
                  itemBuilder: (context, index) {
                    final module = modules[index];
                    final colors = _badgeColorsFor(module, colorScheme);
                    return _ModuleCard(
                      module: module,
                      liveSubtitle: _liveSubtitleFor(module),
                      actionLabel: _actionLabelFor(module),
                      badgeBackground: colors.$1,
                      badgeForeground: colors.$2,
                      isHighlighted:
                          module.id == _openGymModuleId &&
                          _stats.hasActiveWorkout,
                      onTap: () => _launchModule(module),
                      onClearData: () => _confirmClearModuleData(module),
                    );
                  },
                )
              else
                ...modules.map((module) {
                  final colors = _badgeColorsFor(module, colorScheme);
                  return Padding(
                    padding: const EdgeInsets.only(bottom: 12),
                    child: _ModuleCard(
                      module: module,
                      liveSubtitle: _liveSubtitleFor(module),
                      actionLabel: _actionLabelFor(module),
                      badgeBackground: colors.$1,
                      badgeForeground: colors.$2,
                      isHighlighted:
                          module.id == _openGymModuleId &&
                          _stats.hasActiveWorkout,
                      onTap: () => _launchModule(module),
                      onClearData: () => _confirmClearModuleData(module),
                    ),
                  );
                }),
              if (widget.modules == null && !_isAndroid) ...<Widget>[
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    Icon(
                      Icons.info_outline_rounded,
                      size: 16,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        '${FoodTrackerStrings.moduleName} is currently available on Android.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ],
          );
        },
      ),
    );
  }
}

class _SectionLabel extends StatelessWidget {
  const _SectionLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Text(
      text,
      style: theme.textTheme.labelSmall?.copyWith(
        color: theme.colorScheme.onSurfaceVariant,
        fontWeight: FontWeight.w700,
        letterSpacing: 0.8,
      ),
    );
  }
}

class _TodaySummaryStrip extends StatelessWidget {
  const _TodaySummaryStrip({
    required this.stats,
    required this.loading,
    required this.showGym,
    required this.showFood,
    this.onTapGym,
    this.onTapFood,
  });

  final _HubStats stats;
  final bool loading;
  final bool showGym;
  final bool showFood;
  final VoidCallback? onTapGym;
  final VoidCallback? onTapFood;

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final cards = <Widget>[
      if (showGym)
        Expanded(
          child: _SummaryTile(
            icon: stats.hasActiveWorkout
                ? Icons.play_circle_outline_rounded
                : Icons.local_fire_department_rounded,
            iconColor: colorScheme.primary,
            title: loading
                ? '—'
                : stats.hasActiveWorkout
                ? 'In progress'
                : '${stats.workoutsThisWeek} this week',
            subtitle: loading
                ? 'Workouts'
                : stats.hasActiveWorkout
                ? stats.activeWorkoutTitle!
                : stats.workoutsThisWeek == 0
                ? 'No workout yet'
                : 'Keep it going',
            onTap: onTapGym,
          ),
        ),
      if (showFood)
        Expanded(
          child: _SummaryTile(
            icon: Icons.restaurant_rounded,
            iconColor: colorScheme.tertiary,
            title: loading ? '—' : '${stats.todayKcal.round()} kcal',
            subtitle: loading
                ? 'Calories'
                : stats.dailyKcalGoal - stats.todayKcal >= 0
                ? '${(stats.dailyKcalGoal - stats.todayKcal).round()} left today'
                : '${(stats.todayKcal - stats.dailyKcalGoal).round()} over goal',
            progress: loading || stats.dailyKcalGoal <= 0
                ? null
                : (stats.todayKcal / stats.dailyKcalGoal).clamp(0.0, 1.0),
            progressColor: colorScheme.tertiary,
            onTap: onTapFood,
          ),
        ),
    ];

    if (cards.length == 1) {
      return Row(children: cards);
    }
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[cards[0], const SizedBox(width: 12), cards[1]],
      ),
    );
  }
}

class _SummaryTile extends StatelessWidget {
  const _SummaryTile({
    required this.icon,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    this.progress,
    this.progressColor,
    this.onTap,
  });

  final IconData icon;
  final Color iconColor;
  final String title;
  final String subtitle;
  final double? progress;
  final Color? progressColor;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerHigh,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Row(
                children: <Widget>[
                  Icon(icon, size: 18, color: iconColor),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 4),
              Text(
                subtitle,
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
              ),
              if (progress != null) ...<Widget>[
                const SizedBox(height: 8),
                ClipRRect(
                  borderRadius: BorderRadius.circular(4),
                  child: LinearProgressIndicator(
                    value: progress,
                    minHeight: 5,
                    backgroundColor: colorScheme.surfaceContainerHighest,
                    color: progressColor ?? colorScheme.primary,
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

class _ModuleCard extends StatelessWidget {
  const _ModuleCard({
    required this.module,
    required this.liveSubtitle,
    required this.actionLabel,
    required this.badgeBackground,
    required this.badgeForeground,
    required this.isHighlighted,
    required this.onTap,
    required this.onClearData,
  });

  final HealthMiniApp module;
  final String liveSubtitle;
  final String actionLabel;
  final Color badgeBackground;
  final Color badgeForeground;
  final bool isHighlighted;
  final VoidCallback onTap;
  final VoidCallback onClearData;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerHigh,
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: <Widget>[
                  Container(
                    width: 48,
                    height: 48,
                    decoration: BoxDecoration(
                      color: badgeBackground,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    alignment: Alignment.center,
                    child: _buildModuleIcon(module, badgeForeground),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          module.title,
                          style: theme.textTheme.titleMedium?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                        const SizedBox(height: 2),
                        Text(
                          liveSubtitle,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: '${module.title} options',
                    icon: Icon(
                      Icons.more_vert_rounded,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    onSelected: (value) {
                      if (value == 'clear') onClearData();
                    },
                    itemBuilder: (_) => <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'clear',
                        child: Text('Clear ${module.title} local data'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Padding(
                padding: const EdgeInsets.only(right: 8),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: <Widget>[
                    if (isHighlighted || !module.isInstalled)
                      FilledButton(
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: onTap,
                        child: Text(actionLabel),
                      )
                    else
                      FilledButton.tonal(
                        style: FilledButton.styleFrom(
                          visualDensity: VisualDensity.compact,
                        ),
                        onPressed: onTap,
                        child: Text(actionLabel),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildModuleIcon(HealthMiniApp module, Color iconColor) {
    final asset = module.iconAsset;
    if (asset == null) {
      return Icon(module.icon, color: iconColor, size: 24);
    }
    if (asset.toLowerCase().endsWith('.svg')) {
      return SvgPicture.asset(
        asset,
        package: module.iconAssetPackage,
        width: 24,
        height: 24,
        colorFilter: ColorFilter.mode(iconColor, BlendMode.srcIn),
      );
    }
    return ImageIcon(
      AssetImage(asset, package: module.iconAssetPackage),
      color: iconColor,
      size: 24,
    );
  }
}
