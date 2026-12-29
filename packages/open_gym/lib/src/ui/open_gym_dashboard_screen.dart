import 'package:flutter/material.dart';
import 'package:health_keepr/health_keepr.dart';

import '../models/body_measurement.dart';
import '../models/workout_template.dart';
import '../state/analytics_service.dart';
import '../state/open_gym_controller.dart';
import 'active_workout_screen.dart';
import 'community_routines_screen.dart';
import 'exercise_library_screen.dart';
import 'measurements_screen.dart';
import 'open_gym_settings_screen.dart';
import 'programmes_screen.dart';
import 'routine_builder_screen.dart';
import 'stats_screen.dart';
import 'widgets/body_map_widget.dart';
import 'widgets/line_chart_widget.dart';
import 'widgets/plan_sheets.dart';
import 'widgets/routine_glyph_icon.dart';
import 'widgets/undo_toast.dart';

part 'open_gym_home_tab.dart';
part 'open_gym_plan_tab.dart';

/// Main dashboard for OpenGym matching the `[Home, Plan, Start, Stats, Exercises]`
/// navigation bar and Material 3 design.
class OpenGymDashboardScreen extends StatefulWidget {
  const OpenGymDashboardScreen({
    super.key,
    required this.controller,
    required this.onExitModule,
    this.autoStartNextWorkout = false,
    this.openActiveWorkout = false,
  });

  final OpenGymController controller;
  final VoidCallback onExitModule;
  final bool autoStartNextWorkout;
  final bool openActiveWorkout;

  @override
  State<OpenGymDashboardScreen> createState() => _OpenGymDashboardScreenState();
}

class _OpenGymDashboardScreenState extends State<OpenGymDashboardScreen> {
  // 0: Home, 1: Plan, 2: Stats, 3: Exercises
  int _tabIndex = 0;
  bool _hasTriggeredAutoStart = false;

  @override
  void initState() {
    super.initState();
    widget.controller.addListener(_onControllerUpdated);
    _maybeAutoStartNextWorkout();
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerUpdated);
    super.dispose();
  }

  void _onControllerUpdated() {
    _maybeAutoStartNextWorkout();
  }

  void _maybeAutoStartNextWorkout() {
    if (_hasTriggeredAutoStart || widget.controller.isLoading) {
      return;
    }
    _hasTriggeredAutoStart = true;
    if (widget.controller.hasActiveWorkout &&
        (widget.controller.isInActiveWorkoutScreen ||
            widget.autoStartNextWorkout ||
            widget.openActiveWorkout)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) return;
        _openActiveWorkout();
      });
      return;
    }
    if (!widget.autoStartNextWorkout) {
      return;
    }
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _onStartTap();
    });
  }

  void _openActiveWorkout() {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: ActiveWorkoutScreen.routeName),
        builder: (_) => ActiveWorkoutScreen(controller: widget.controller),
      ),
    );
  }

  void _onStartTap() {
    if (widget.controller.hasActiveWorkout) {
      _openActiveWorkout();
      return;
    }
    final next = widget.controller.todaysScheduledTemplate();
    if (next != null) {
      widget.controller.startFromTemplate(next);
    } else {
      widget.controller.startEmptyWorkout();
    }
    _openActiveWorkout();
  }

  Future<void> _showWorkoutPickerSheet() async {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        shrinkWrap: true,
        children: <Widget>[
          Text(
            'Choose a workout',
            style: Theme.of(sheetCtx).textTheme.titleLarge,
          ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: () {
              Navigator.of(sheetCtx).pop();
              widget.controller.startEmptyWorkout();
              _openActiveWorkout();
            },
            icon: const Icon(Icons.add),
            label: const Text('Start Empty Workout'),
          ),
          const SizedBox(height: 12),
          ...widget.controller.templates.map(
            (t) => Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: RoutineGlyphBadge(iconKey: t.iconKey),
                title: Text(t.name),
                subtitle: Text('${t.entries.length} exercises'),
                trailing: const Icon(Icons.play_arrow_rounded),
                onTap: () {
                  Navigator.of(sheetCtx).pop();
                  widget.controller.startFromTemplate(t);
                  _openActiveWorkout();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;

    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final loading = widget.controller.isLoading;
        return Scaffold(
          body: SafeArea(
            bottom: false,
            child: loading
                ? const Center(child: CircularProgressIndicator())
                : IndexedStack(
                    index: _tabIndex,
                    children: <Widget>[
                      _HomeTab(
                        controller: widget.controller,
                        onExitModule: widget.onExitModule,
                        onChooseWorkout: _showWorkoutPickerSheet,
                        onStartTemplate: (t) {
                          widget.controller.startFromTemplate(t);
                          _openActiveWorkout();
                        },
                      ),
                      _PlanTab(
                        controller: widget.controller,
                        onOpenMuscleVolume: () => setState(() => _tabIndex = 2),
                      ),
                      StatsScreen(
                        controller: widget.controller,
                        embedded: true,
                      ),
                      ExerciseLibraryScreen(controller: widget.controller),
                    ],
                  ),
          ),
          bottomNavigationBar: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              if (widget.controller.hasActiveWorkout)
                Material(
                  color: colorScheme.primaryContainer,
                  child: ListTile(
                    leading: Icon(
                      Icons.timer_outlined,
                      color: colorScheme.onPrimaryContainer,
                    ),
                    title: Text(
                      widget.controller.activeWorkout!.title,
                      style: TextStyle(color: colorScheme.onPrimaryContainer),
                    ),
                    subtitle: Text(
                      'Workout in progress',
                      style: TextStyle(color: colorScheme.onPrimaryContainer),
                    ),
                    trailing: FilledButton(
                      onPressed: _openActiveWorkout,
                      child: const Text('Resume'),
                    ),
                  ),
                ),
              BottomAppBar(
                height: 76,
                padding: const EdgeInsets.symmetric(horizontal: 4),
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceAround,
                  children: <Widget>[
                    _NavTabItem(
                      icon: Icons.home_outlined,
                      activeIcon: Icons.home,
                      label: 'Home',
                      selected: _tabIndex == 0,
                      onTap: () => setState(() => _tabIndex = 0),
                    ),
                    _NavTabItem(
                      icon: Icons.calendar_today_outlined,
                      activeIcon: Icons.calendar_today,
                      label: 'Plan',
                      selected: _tabIndex == 1,
                      onTap: () => setState(() => _tabIndex = 1),
                    ),
                    _CenterStartButton(
                      isActive: widget.controller.hasActiveWorkout,
                      onTap: _onStartTap,
                      onLongPress: _showWorkoutPickerSheet,
                    ),
                    _NavTabItem(
                      icon: Icons.bar_chart_outlined,
                      activeIcon: Icons.bar_chart_rounded,
                      label: 'Stats',
                      selected: _tabIndex == 2,
                      onTap: () => setState(() => _tabIndex = 2),
                    ),
                    _NavTabItem(
                      icon: Icons.fitness_center_outlined,
                      activeIcon: Icons.fitness_center,
                      label: 'Exercises',
                      selected: _tabIndex == 3,
                      onTap: () => setState(() => _tabIndex = 3),
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _NavTabItem extends StatelessWidget {
  const _NavTabItem({
    required this.icon,
    required this.activeIcon,
    required this.label,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final IconData activeIcon;
  final String label;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final color = selected ? colorScheme.primary : colorScheme.onSurfaceVariant;

    return Expanded(
      child: InkWell(
        borderRadius: BorderRadius.circular(12),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 6),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Icon(selected ? activeIcon : icon, color: color, size: 22),
              const SizedBox(height: 2),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: color,
                  fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _CenterStartButton extends StatelessWidget {
  const _CenterStartButton({
    required this.isActive,
    required this.onTap,
    required this.onLongPress,
  });

  final bool isActive;
  final VoidCallback onTap;
  final VoidCallback onLongPress;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 6),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Material(
            color: colorScheme.primary,
            shape: const CircleBorder(),
            elevation: 3,
            child: InkWell(
              customBorder: const CircleBorder(),
              onTap: onTap,
              onLongPress: onLongPress,
              child: SizedBox(
                width: 48,
                height: 48,
                child: Icon(
                  isActive ? Icons.timer : Icons.play_arrow_rounded,
                  color: colorScheme.onPrimary,
                  size: 28,
                ),
              ),
            ),
          ),
          const SizedBox(height: 2),
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: onTap,
            onLongPress: onLongPress,
            child: Text(
              isActive ? 'Active' : 'Start',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.primary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
