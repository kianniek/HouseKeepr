import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../models/exercise_set.dart';
import '../models/workout_log.dart';
import '../state/open_gym_controller.dart';
import '../state/personal_record_service.dart';
import 'widgets/body_map_widget.dart';
import 'widgets/exercise_media_view.dart';
import 'widgets/exercise_menu_sheet.dart';
import 'widgets/workout_session_sheets.dart';

part 'active_workout_widgets.dart';

/// Live workout session logger matching the `GymSessionStart` screenshots
/// with Material 3 components.
class ActiveWorkoutScreen extends StatefulWidget {
  const ActiveWorkoutScreen({super.key, required this.controller});

  static const String routeName = '/active_workout';

  final OpenGymController controller;

  @override
  State<ActiveWorkoutScreen> createState() => _ActiveWorkoutScreenState();
}

class _ActiveWorkoutScreenState extends State<ActiveWorkoutScreen> {
  int _lastRestCompletedNonce = 0;
  bool _showScreenFlash = false;
  final Set<String> _expandedAnimationIds = <String>{};
  final Set<String> _collapsedAnimationIds = <String>{};
  final Set<String> _expandedCompletedEntryIds = <String>{};
  final Map<String, bool> _animationPlaying = <String, bool>{};
  int? _focusSetIndexOverride;

  int? _adjacentEntryIndex(
    List<WorkoutEntry> entries,
    int current,
    int delta,
    bool skipCompleted,
  ) {
    for (var i = current + delta; i >= 0 && i < entries.length; i += delta) {
      if (!skipCompleted) return i;
      final complete =
          entries[i].sets.isNotEmpty &&
          entries[i].sets.every((s) => s.isCompleted);
      if (!complete) return i;
    }
    return null;
  }

  @override
  void initState() {
    super.initState();
    _lastRestCompletedNonce = widget.controller.restCompletedNonce;
    widget.controller.addListener(_onControllerChanged);
    widget.controller.setInActiveWorkoutScreen(true);
  }

  @override
  void dispose() {
    widget.controller.removeListener(_onControllerChanged);
    if (widget.controller.hasActiveWorkout) {
      widget.controller.setInActiveWorkoutScreen(false);
    }
    super.dispose();
  }

  void _onControllerChanged() {
    final nonce = widget.controller.restCompletedNonce;
    if (nonce != _lastRestCompletedNonce) {
      _lastRestCompletedNonce = nonce;
      if (widget.controller.preferences.flashScreen && mounted) {
        setState(() => _showScreenFlash = true);
        Future<void>.delayed(const Duration(milliseconds: 350), () {
          if (mounted) setState(() => _showScreenFlash = false);
        });
      }
    }
  }

  String _formatDuration(int totalSeconds) {
    final hours = totalSeconds ~/ 3600;
    final minutes = (totalSeconds % 3600) ~/ 60;
    final seconds = totalSeconds % 60;
    final mm = minutes.toString().padLeft(2, '0');
    final ss = seconds.toString().padLeft(2, '0');
    if (hours > 0) return '$hours:$mm:$ss';
    return '$minutes:$ss';
  }

  Future<void> _addExercise() async {
    final picked = await showAddExerciseSheet(
      context,
      controller: widget.controller,
    );
    if (picked != null) {
      widget.controller.addExerciseToActiveWorkout(picked);
      final count = widget.controller.activeWorkout?.entries.length ?? 1;
      widget.controller.setSelectedEntryIndex((count - 1).clamp(0, count));
    }
  }

  Future<void> _openWorkoutMenu() async {
    final action = await showWorkoutMenuSheet(
      context,
      controller: widget.controller,
    );
    if (!mounted) return;
    if (action == WorkoutMenuAction.addExercise) {
      await _addExercise();
    }
  }

  Future<void> _openFinishFlow() async {
    final workout = widget.controller.activeWorkout;
    if (workout == null) return;

    final choice = await showFinishWorkoutSheet(context, workout: workout);
    if (!mounted || choice == null) return;

    if (choice == FinishWorkoutChoice.discardWorkout) {
      final confirmed = await showDiscardWorkoutDialog(context);
      if (confirmed == true) {
        widget.controller.discardWorkout();
        if (mounted) Navigator.of(context).pop();
      }
      return;
    }

    final prCount = widget.controller.sessionPrs.length;
    final completed = await widget.controller.finishWorkout();
    if (!mounted) return;
    if (completed != null) {
      await showWorkoutCompleteSummarySheet(
        context,
        controller: widget.controller,
        completed: completed,
        prCount: prCount,
      );
    }
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final controller = widget.controller;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final workout = controller.activeWorkout;
        if (workout == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Workout')),
            body: const Center(child: Text('No active workout.')),
          );
        }

        final prefs = controller.preferences;
        final unit = prefs.weightUnit;
        final totalSets = workout.totalSetsCount;
        final doneSets = workout.completedSetsCount;
        final progress = totalSets > 0 ? doneSets / totalSets : 0.0;
        final layout = prefs.workoutLayout;

        final selectedIndex = workout.entries.isEmpty
            ? 0
            : controller.selectedEntryIndex.clamp(
                0,
                workout.entries.length - 1,
              );

        final currentEntry = workout.entries.isNotEmpty
            ? workout.entries[selectedIndex]
            : null;
        final activeBodyParts = <String, int>{
          for (final e in workout.entries) e.bodyPart: 4,
        };

        return Stack(
          children: <Widget>[
            Scaffold(
              appBar: AppBar(
                leading: IconButton.filledTonal(
                  tooltip: 'Minimize workout',
                  icon: const Icon(Icons.keyboard_arrow_down),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                centerTitle: true,
                title: Column(
                  children: <Widget>[
                    Text(
                      workout.title,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    ValueListenableBuilder<int>(
                      valueListenable: controller.elapsedSecondsNotifier,
                      builder: (_, elapsed, _) => Text.rich(
                        TextSpan(
                          children: <InlineSpan>[
                            if (controller.isPaused)
                              TextSpan(
                                text: 'Paused ',
                                style: TextStyle(
                                  color: colorScheme.tertiary,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            TextSpan(
                              text:
                                  '${_formatDuration(elapsed)} • $doneSets/$totalSets sets',
                            ),
                          ],
                        ),
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
                actions: <Widget>[
                  IconButton.filledTonal(
                    tooltip: 'Workout menu',
                    icon: const Icon(Icons.more_horiz),
                    onPressed: _openWorkoutMenu,
                  ),
                  const SizedBox(width: 6),
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: FilledButton(
                      onPressed: _openFinishFlow,
                      child: const Text('Finish'),
                    ),
                  ),
                ],
              ),
              body: Column(
                children: <Widget>[
                  Padding(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 4),
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: LinearProgressIndicator(
                            value: progress.clamp(0.0, 1.0),
                            borderRadius: BorderRadius.circular(4),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Text(
                          '${workout.totalVolume.toStringAsFixed(0)} $unit',
                          style: theme.textTheme.labelMedium?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (controller.isPaused)
                    _PausedWorkoutBanner(onResume: controller.togglePause),
                  if (workout.entries.isNotEmpty && layout != 'list')
                    Padding(
                      padding: const EdgeInsets.fromLTRB(16, 6, 16, 6),
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: SingleChildScrollView(
                              scrollDirection: Axis.horizontal,
                              child: Row(
                                children: _buildMergedStepperChips(
                                  context,
                                  workout: workout,
                                  selectedIndex: selectedIndex,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () =>
                                _showWhatThisSessionHitsModal(context, workout),
                            child: SizedBox(
                              width: 72,
                              child: BodyMapWidget(
                                weeklySetsByBodyPart: activeBodyParts,
                                compact: true,
                                showHeader: false,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  Expanded(
                    child: currentEntry == null
                        ? Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  Icons.fitness_center_rounded,
                                  size: 48,
                                  color: colorScheme.onSurfaceVariant,
                                ),
                                const SizedBox(height: 12),
                                Text(
                                  'No exercises yet',
                                  style: theme.textTheme.titleMedium,
                                ),
                                const SizedBox(height: 8),
                                FilledButton.icon(
                                  onPressed: _addExercise,
                                  icon: const Icon(Icons.add),
                                  label: const Text('Add Exercise'),
                                ),
                              ],
                            ),
                          )
                        : ListView(
                            padding: EdgeInsets.fromLTRB(
                              16,
                              8,
                              16,
                              24 + MediaQuery.paddingOf(context).bottom,
                            ),
                            children: <Widget>[
                              if (layout == 'focus')
                                _buildFocusSection(
                                  context,
                                  entryIndex: selectedIndex,
                                  entry: currentEntry,
                                  unit: unit,
                                )
                              else if (layout == 'list')
                                ...List<Widget>.generate(
                                  workout.entries.length,
                                  (idx) => Padding(
                                    padding: const EdgeInsets.only(bottom: 16),
                                    child: _buildExerciseSection(
                                      context,
                                      entryIndex: idx,
                                      entry: workout.entries[idx],
                                      workout: workout,
                                      unit: unit,
                                      compact: false,
                                    ),
                                  ),
                                )
                              else
                                _buildExerciseSection(
                                  context,
                                  entryIndex: selectedIndex,
                                  entry: currentEntry,
                                  workout: workout,
                                  unit: unit,
                                  compact: layout == 'compact',
                                ),
                              if (layout != 'list') ...<Widget>[
                                const SizedBox(height: 12),
                                Builder(
                                  builder: (context) {
                                    final prevIdx = _adjacentEntryIndex(
                                      workout.entries,
                                      selectedIndex,
                                      -1,
                                      controller.preferences.skipCompleted,
                                    );
                                    final nextIdx = _adjacentEntryIndex(
                                      workout.entries,
                                      selectedIndex,
                                      1,
                                      controller.preferences.skipCompleted,
                                    );
                                    return Row(
                                      mainAxisAlignment:
                                          MainAxisAlignment.spaceBetween,
                                      children: <Widget>[
                                        TextButton.icon(
                                          onPressed: prevIdx != null
                                              ? () => controller
                                                    .setSelectedEntryIndex(
                                                      prevIdx,
                                                    )
                                              : null,
                                          icon: const Icon(Icons.chevron_left),
                                          label: const Text('Prev'),
                                        ),
                                        TextButton(
                                          onPressed: nextIdx != null
                                              ? () => controller
                                                    .setSelectedEntryIndex(
                                                      nextIdx,
                                                    )
                                              : null,
                                          child: const Row(
                                            mainAxisSize: MainAxisSize.min,
                                            children: <Widget>[
                                              Text('Next'),
                                              SizedBox(width: 4),
                                              Icon(Icons.chevron_right),
                                            ],
                                          ),
                                        ),
                                      ],
                                    );
                                  },
                                ),
                              ],
                              const SizedBox(height: 8),
                              Card(
                                child: Column(
                                  children: <Widget>[
                                    ListTile(
                                      leading: Icon(
                                        Icons.add_circle_outline,
                                        color: colorScheme.primary,
                                      ),
                                      title: Text(
                                        'Add exercise',
                                        style: TextStyle(
                                          color: colorScheme.primary,
                                        ),
                                      ),
                                      onTap: _addExercise,
                                    ),
                                    const Divider(height: 1),
                                    ListTile(
                                      leading: const Icon(
                                        Icons.sticky_note_2_outlined,
                                      ),
                                      title: Text(
                                        (workout.notes?.isNotEmpty ?? false)
                                            ? 'Session note'
                                            : 'Add session note',
                                      ),
                                      subtitle:
                                          (workout.notes?.isNotEmpty ?? false)
                                          ? Text(
                                              workout.notes!,
                                              maxLines: 2,
                                              overflow: TextOverflow.ellipsis,
                                            )
                                          : null,
                                      trailing: const Icon(Icons.chevron_right),
                                      onTap: () => showSessionNoteSheet(
                                        context,
                                        controller: controller,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(height: 12),
                              Builder(
                                builder: (context) {
                                  final doneExercises = workout.entries
                                      .where(
                                        (e) =>
                                            e.sets.isNotEmpty &&
                                            e.sets.every((s) => s.isCompleted),
                                      )
                                      .length;
                                  return Center(
                                    child: TextButton(
                                      onPressed: _openFinishFlow,
                                      child: Text(
                                        'Finish workout early · $doneExercises/${workout.entries.length} exercises ($doneSets/$totalSets sets)',
                                        style: theme.textTheme.bodySmall
                                            ?.copyWith(
                                              color:
                                                  colorScheme.onSurfaceVariant,
                                            ),
                                      ),
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                  ),
                ],
              ),
              bottomNavigationBar: controller.isResting
                  ? ValueListenableBuilder<int>(
                      valueListenable: controller.restRemainingSecondsNotifier,
                      builder: (_, remaining, _) => _RestTimerBanner(
                        remainingSeconds: remaining,
                        totalSeconds: controller.restTotalSeconds,
                        formattedTime: _formatDuration(remaining),
                        isPaused: controller.isPaused,
                        onTogglePause: controller.togglePause,
                        onPickTime: () => _showRestTimeLeftPicker(
                          context,
                          remainingSeconds: remaining,
                        ),
                        onAdjust: controller.addRest,
                        onSkip: controller.skipRest,
                      ),
                    )
                  : null,
            ),
            if (_showScreenFlash)
              Positioned.fill(
                child: IgnorePointer(
                  child: AnimatedOpacity(
                    opacity: _showScreenFlash ? 0.65 : 0.0,
                    duration: const Duration(milliseconds: 200),
                    child: Container(color: colorScheme.primary),
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildExerciseSection(
    BuildContext context, {
    required int entryIndex,
    required WorkoutEntry entry,
    required WorkoutLog workout,
    required String unit,
    required bool compact,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final controller = widget.controller;
    final prefs = controller.preferences;
    final animSize = prefs.exerciseAnimationSize;
    final effortMode = prefs.effortMode;
    final swipeEnabled = prefs.swipeActionsEnabled;
    final isEntryComplete =
        entry.sets.isNotEmpty && entry.sets.every((s) => s.isCompleted);

    if (prefs.collapseCompleted &&
        isEntryComplete &&
        !_expandedCompletedEntryIds.contains(entry.exerciseId)) {
      return Card(
        child: ListTile(
          leading: Icon(Icons.check_circle, color: colorScheme.primary),
          title: Text(entry.exerciseName),
          subtitle: Text(
            '${entry.sets.where((s) => s.isCompleted).length}/${entry.sets.length} sets completed',
          ),
          trailing: const Icon(Icons.expand_more),
          onTap: () =>
              setState(() => _expandedCompletedEntryIds.add(entry.exerciseId)),
        ),
      );
    }

    final isExpanded =
        animSize != 'hidden' &&
        ((animSize == 'full' &&
                !_collapsedAnimationIds.contains(entry.exerciseId)) ||
            _expandedAnimationIds.contains(entry.exerciseId));
    final isPlaying = _animationPlaying[entry.exerciseId] ?? true;
    final prescription = controller.prescribeForActiveEntry(entry);
    final baseline = controller.recordBaselineFor(
      entry.exerciseId,
      name: entry.exerciseName,
    );
    final workSets = entry.sets.where((s) => !s.isWarmup).toList();
    final planReps = workSets.isNotEmpty
        ? workSets.first.reps
        : prescription.reps;
    final showBarbellPlates =
        controller.isModuleEnabled('plate_calculator') &&
        (entry.equipment.toLowerCase().contains('barbell') ||
            entry.equipment.toLowerCase().contains('smith'));
    final equipNote = controller.equipmentCompatibilityNote(entry);

    final supersetBanner = _buildSupersetBanner(
      context,
      workout: workout,
      entryIndex: entryIndex,
      entry: entry,
      isListLayout: workout.entries.length > 1 && prefs.workoutLayout == 'list',
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        if (supersetBanner != null) ...<Widget>[
          supersetBanner,
          const SizedBox(height: 8),
        ],
        if (isExpanded) ...<Widget>[
          Stack(
            children: <Widget>[
              GestureDetector(
                onTap: () => setState(() {
                  _animationPlaying[entry.exerciseId] = !isPlaying;
                }),
                child: ExerciseAnimationView(
                  exerciseId: entry.exerciseId,
                  controller: controller,
                  height: null,
                  isPlaying: isPlaying,
                ),
              ),
              Positioned(
                left: 12,
                bottom: 12,
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: colorScheme.inverseSurface.withValues(
                      alpha: 0.78,
                    ),
                    foregroundColor: colorScheme.onInverseSurface,
                  ),
                  onPressed: () => setState(() {
                    _expandedAnimationIds.remove(entry.exerciseId);
                    _collapsedAnimationIds.add(entry.exerciseId);
                  }),
                  icon: const Icon(Icons.close_fullscreen, size: 16),
                  label: const Text('Minimize'),
                ),
              ),
              Positioned(
                right: 12,
                bottom: 12,
                child: FilledButton.tonalIcon(
                  style: FilledButton.styleFrom(
                    visualDensity: VisualDensity.compact,
                    backgroundColor: colorScheme.inverseSurface.withValues(
                      alpha: 0.78,
                    ),
                    foregroundColor: colorScheme.onInverseSurface,
                  ),
                  onPressed: () => setState(() {
                    _animationPlaying[entry.exerciseId] = !isPlaying;
                  }),
                  icon: Icon(
                    isPlaying ? Icons.pause : Icons.play_arrow,
                    size: 16,
                  ),
                  label: Text(isPlaying ? 'Tap to pause' : 'Tap to play'),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
        ],
        Row(
          children: <Widget>[
            if (animSize != 'hidden' && !isExpanded) ...<Widget>[
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => setState(() {
                  _collapsedAnimationIds.remove(entry.exerciseId);
                  _expandedAnimationIds.add(entry.exerciseId);
                  _animationPlaying[entry.exerciseId] = true;
                }),
                child: ExerciseStillThumbnail(
                  exerciseId: entry.exerciseId,
                  mediaService: controller.mediaService,
                  serverUrl: controller.serverConnection?.serverUrl,
                  size: 52,
                  showMaximizeBadge: true,
                ),
              ),
              const SizedBox(width: 12),
            ],
            Expanded(
              child: Text(
                entry.exerciseName,
                style:
                    (compact
                            ? theme.textTheme.titleMedium
                            : theme.textTheme.titleLarge)
                        ?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            if (compact)
              IconButton(
                tooltip: 'How to do it',
                icon: const Icon(Icons.info_outline),
                onPressed: () => _showCompactHowToDoIt(context, entry),
              ),
            IconButton.filledTonal(
              tooltip: 'Exercise options',
              icon: const Icon(Icons.more_horiz),
              onPressed: () => showExerciseMenuSheet(
                context,
                controller: controller,
                entryIndex: entryIndex,
              ),
            ),
          ],
        ),
        if (!workout.countForProgression ||
            !entry.countForProgression) ...<Widget>[
          const SizedBox(height: 6),
          Row(
            children: <Widget>[
              Icon(
                Icons.trending_down_outlined,
                size: 16,
                color: colorScheme.tertiary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text(
                  'Not counted for progression',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.tertiary,
                  ),
                ),
              ),
              TextButton(
                style: TextButton.styleFrom(
                  visualDensity: VisualDensity.compact,
                  padding: const EdgeInsets.symmetric(horizontal: 10),
                ),
                onPressed: () {
                  if (!workout.countForProgression) {
                    controller.setCountForProgression(true);
                  }
                  if (!entry.countForProgression) {
                    controller.setEntryCountForProgression(entryIndex, true);
                  }
                },
                child: const Text('Undo'),
              ),
            ],
          ),
        ],
        if (entry.notes?.isNotEmpty ?? false) ...<Widget>[
          const SizedBox(height: 6),
          Text(
            entry.notes!,
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (!compact) ...<Widget>[
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            children: <Widget>[
              Chip(
                label: Text(entry.bodyPart),
                visualDensity: VisualDensity.compact,
              ),
              Chip(
                label: Text(entry.equipment),
                visualDensity: VisualDensity.compact,
              ),
              if (equipNote != null)
                Chip(
                  label: Text(equipNote),
                  visualDensity: VisualDensity.compact,
                ),
              if (baseline.bestWeight > 0)
                Chip(
                  label: Text(
                    'Best: ${baseline.bestWeight % 1 == 0 ? baseline.bestWeight.toInt() : baseline.bestWeight.toStringAsFixed(1)} $unit',
                  ),
                  visualDensity: VisualDensity.compact,
                ),
              if (prefs.howCloseToRecord &&
                  baseline.bestWeight > 0) ...<Widget>[
                Builder(
                  builder: (context) {
                    final maxCurrentWeight = workSets.fold<double>(
                      0,
                      (m, s) => s.weight > m ? s.weight : m,
                    );
                    if (maxCurrentWeight > 0 &&
                        maxCurrentWeight < baseline.bestWeight) {
                      final diff = baseline.bestWeight - maxCurrentWeight;
                      final diffStr = diff % 1 == 0
                          ? diff.toInt().toString()
                          : diff.toStringAsFixed(1);
                      return Chip(
                        label: Text('$diffStr $unit to PR'),
                        visualDensity: VisualDensity.compact,
                      );
                    }
                    if (maxCurrentWeight == baseline.bestWeight) {
                      return const Chip(
                        label: Text('At PR weight'),
                        visualDensity: VisualDensity.compact,
                      );
                    }
                    return const SizedBox.shrink();
                  },
                ),
              ],
            ],
          ),
        ],
        const SizedBox(height: 8),
        Text(
          'Plan: ${workSets.length} × $planReps',
          style: theme.textTheme.bodySmall?.copyWith(
            color: colorScheme.onSurfaceVariant,
          ),
        ),
        if (prefs.compareSetsWithLastTime &&
            prescription.lastSessionSummary != null) ...<Widget>[
          const SizedBox(height: 2),
          Text(
            'Last time (${prescription.lastSessionDate ?? ''}): ${prescription.lastSessionSummary}',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ],
        if (controller.isModuleEnabled('progression')) ...<Widget>[
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Icon(
                Icons.lightbulb_outline,
                size: 16,
                color: colorScheme.primary,
              ),
              const SizedBox(width: 6),
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: <InlineSpan>[
                      TextSpan(
                        text: '${prescription.policyTitle} · ',
                        style: TextStyle(
                          color: colorScheme.primary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      TextSpan(
                        text: prescription.insightReason,
                        style: TextStyle(color: colorScheme.onSurfaceVariant),
                      ),
                    ],
                  ),
                  style: theme.textTheme.bodySmall,
                ),
              ),
            ],
          ),
        ],
        const SizedBox(height: 8),
        Card(
          child: Padding(
            padding: EdgeInsets.all(compact ? 10 : 14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    const SizedBox(width: 36),
                    Expanded(
                      child: Center(
                        child: Text(
                          entry.mode == ExerciseMode.cardio
                              ? 'Speed (${prefs.speedUnit})'
                              : 'Weight ($unit)',
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Center(
                        child: Text(
                          entry.mode == ExerciseMode.time
                              ? 'Sec'
                              : entry.mode == ExerciseMode.distance
                              ? 'Meters'
                              : entry.mode == ExerciseMode.cardio
                              ? 'Min'
                              : 'Reps',
                          style: theme.textTheme.labelMedium,
                        ),
                      ),
                    ),
                    if (effortMode != 'off') ...<Widget>[
                      const SizedBox(width: 8),
                      SizedBox(
                        width: 44,
                        child: Center(
                          child: Text(
                            effortMode.toUpperCase(),
                            style: theme.textTheme.labelMedium,
                          ),
                        ),
                      ),
                    ],
                    const SizedBox(width: 44),
                  ],
                ),
                const SizedBox(height: 8),
                ..._buildGroupedSetRows(
                  context,
                  entryIndex: entryIndex,
                  entry: entry,
                  unit: unit,
                  effortMode: effortMode,
                  swipeEnabled: swipeEnabled,
                  showBarbellPlates: showBarbellPlates,
                ),
                const SizedBox(height: 4),
                TextButton.icon(
                  onPressed: () => controller.addSet(entryIndex),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add set'),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildFocusSection(
    BuildContext context, {
    required int entryIndex,
    required WorkoutEntry entry,
    required String unit,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final controller = widget.controller;
    final workout = controller.activeWorkout!;
    final effortMode = controller.preferences.effortMode;
    final nextIdx = entry.sets.indexWhere((s) => !s.isCompleted);
    final defaultIdx = nextIdx >= 0 ? nextIdx : (entry.sets.length - 1);
    final activeSetIdx = entry.sets.isEmpty
        ? 0
        : (_focusSetIndexOverride ?? defaultIdx).clamp(
            0,
            entry.sets.length - 1,
          );
    final set = entry.sets.isNotEmpty ? entry.sets[activeSetIdx] : null;
    final supersetBanner = _buildSupersetBanner(
      context,
      workout: workout,
      entryIndex: entryIndex,
      entry: entry,
      isListLayout: false,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (supersetBanner != null) ...<Widget>[
          supersetBanner,
          const SizedBox(height: 8),
        ],
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        entry.exerciseName,
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                    Chip(
                      avatar: const Icon(Icons.timer_outlined, size: 16),
                      label: Text('Rest ${formatRestLabel(entry.restSeconds)}'),
                      visualDensity: VisualDensity.compact,
                    ),
                    const SizedBox(width: 4),
                    IconButton.filledTonal(
                      tooltip: 'Exercise options',
                      icon: const Icon(Icons.more_horiz),
                      onPressed: () => showExerciseMenuSheet(
                        context,
                        controller: controller,
                        entryIndex: entryIndex,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                if (set == null)
                  FilledButton.icon(
                    onPressed: () => controller.addSet(entryIndex),
                    icon: const Icon(Icons.add),
                    label: const Text('Add set'),
                  )
                else ...<Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: Text(
                          nextIdx < 0
                              ? 'All ${entry.sets.length} sets completed!'
                              : 'Set ${activeSetIdx + 1} of ${entry.sets.length}',
                          style: theme.textTheme.titleMedium?.copyWith(
                            color: colorScheme.primary,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: () => _showSetNumberMenu(
                          context,
                          entryIndex,
                          activeSetIdx,
                        ),
                        icon: const Icon(Icons.tune, size: 18),
                        label: const Text('Set menu'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    children: List<Widget>.generate(entry.sets.length, (i) {
                      final s = entry.sets[i];
                      final isCurrent = i == activeSetIdx;
                      return InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => setState(() => _focusSetIndexOverride = i),
                        child: Container(
                          width: isCurrent ? 24 : 10,
                          height: 10,
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(5),
                            color: s.isCompleted
                                ? colorScheme.primary
                                : isCurrent
                                ? colorScheme.tertiary
                                : colorScheme.surfaceContainerHighest,
                          ),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 16),
                  Text('Weight ($unit)', style: theme.textTheme.labelMedium),
                  const SizedBox(height: 6),
                  _NumericStepperPill(
                    displayText: set.weight % 1 == 0
                        ? set.weight.toInt().toString()
                        : set.weight.toStringAsFixed(1),
                    allowDecimal: true,
                    onMinus: () => controller.updateSet(
                      entryIndex,
                      activeSetIdx,
                      weight: (set.weight - 1).clamp(0, 9999).toDouble(),
                    ),
                    onPlus: () => controller.updateSet(
                      entryIndex,
                      activeSetIdx,
                      weight: (set.weight + 1).clamp(0, 9999).toDouble(),
                    ),
                    onSubmitted: (raw) {
                      final parsed = double.tryParse(raw.replaceAll(',', '.'));
                      if (parsed != null && parsed >= 0) {
                        controller.updateSet(
                          entryIndex,
                          activeSetIdx,
                          weight: parsed.clamp(0, 9999).toDouble(),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 14),
                  Text(
                    entry.mode == ExerciseMode.time ? 'Seconds' : 'Reps',
                    style: theme.textTheme.labelMedium,
                  ),
                  const SizedBox(height: 6),
                  _NumericStepperPill(
                    displayText: entry.mode == ExerciseMode.time
                        ? '${set.durationSeconds ?? set.reps}'
                        : '${set.reps}',
                    onMinus: () {
                      if (entry.mode == ExerciseMode.time) {
                        final cur = set.durationSeconds ?? set.reps;
                        controller.updateSet(
                          entryIndex,
                          activeSetIdx,
                          durationSeconds: (cur - 5).clamp(0, 3600),
                        );
                      } else {
                        controller.updateSet(
                          entryIndex,
                          activeSetIdx,
                          reps: (set.reps - 1).clamp(0, 999),
                        );
                      }
                    },
                    onPlus: () {
                      if (entry.mode == ExerciseMode.time) {
                        final cur = set.durationSeconds ?? set.reps;
                        controller.updateSet(
                          entryIndex,
                          activeSetIdx,
                          durationSeconds: (cur + 5).clamp(0, 3600),
                        );
                      } else {
                        controller.updateSet(
                          entryIndex,
                          activeSetIdx,
                          reps: set.reps + 1,
                        );
                      }
                    },
                    onSubmitted: (raw) {
                      final parsed = int.tryParse(raw);
                      if (parsed != null && parsed >= 0) {
                        if (entry.mode == ExerciseMode.time) {
                          controller.updateSet(
                            entryIndex,
                            activeSetIdx,
                            durationSeconds: parsed.clamp(0, 3600),
                          );
                        } else {
                          controller.updateSet(
                            entryIndex,
                            activeSetIdx,
                            reps: parsed.clamp(0, 999),
                          );
                        }
                      }
                    },
                  ),
                  if (entry.mode == ExerciseMode.time &&
                      !set.isCompleted) ...<Widget>[
                    const SizedBox(height: 10),
                    Center(
                      child: _WorkHoldTimerChip(
                        targetSeconds: (set.durationSeconds ?? set.reps) > 0
                            ? (set.durationSeconds ?? set.reps)
                            : 30,
                        autoStart: controller.preferences.timedHoldsAutoStart,
                        keepTimingAfterTarget:
                            controller.preferences.keepTimingAfterTarget,
                        onCompleted: () => controller.toggleSetCompleted(
                          entryIndex,
                          activeSetIdx,
                        ),
                      ),
                    ),
                  ],
                  const SizedBox(height: 16),
                  Row(
                    children: <Widget>[
                      if (effortMode != 'off' &&
                          (!set.isWarmup ||
                              controller
                                  .preferences
                                  .rateWarmupsToo)) ...<Widget>[
                        Expanded(
                          child: OutlinedButton(
                            onPressed: () => _showEffortModal(
                              context,
                              entryIndex,
                              activeSetIdx,
                            ),
                            child: Text(
                              '${effortMode.toUpperCase()}: ${_effortDisplayText(set, effortMode)}',
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                      ],
                      Expanded(
                        child: OutlinedButton(
                          onPressed: activeSetIdx < entry.sets.length - 1
                              ? () => setState(
                                  () =>
                                      _focusSetIndexOverride = activeSetIdx + 1,
                                )
                              : null,
                          child: const Text('Skip set'),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  FilledButton.icon(
                    onPressed: () {
                      setState(() => _focusSetIndexOverride = null);
                      final earned = controller.toggleSetCompleted(
                        entryIndex,
                        activeSetIdx,
                      );
                      if (earned.isNotEmpty &&
                          controller.preferences.cheerOnRecord) {
                        ScaffoldMessenger.of(context).showSnackBar(
                          SnackBar(
                            content: Text('New PR on ${entry.exerciseName}!'),
                            duration: const Duration(seconds: 2),
                          ),
                        );
                      }
                    },
                    icon: Icon(
                      set.isCompleted ? Icons.check_circle : Icons.check,
                    ),
                    label: Text(set.isCompleted ? 'Completed' : 'Complete Set'),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  List<Widget> _buildMergedStepperChips(
    BuildContext context, {
    required WorkoutLog workout,
    required int selectedIndex,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final chips = <Widget>[];
    var i = 0;
    while (i < workout.entries.length) {
      final entry = workout.entries[i];
      final sid = entry.supersetId;
      var end = i;
      if (sid != null) {
        while (end + 1 < workout.entries.length &&
            workout.entries[end + 1].supersetId == sid) {
          end++;
        }
      }
      final isSelected = selectedIndex >= i && selectedIndex <= end;
      final label = i == end ? '${i + 1}' : '${i + 1}–${end + 1}';
      final targetIndex = i;
      chips.add(
        Padding(
          padding: const EdgeInsets.only(right: 8),
          child: InkWell(
            borderRadius: BorderRadius.circular(20),
            onTap: () {
              setState(() => _focusSetIndexOverride = null);
              widget.controller.setSelectedEntryIndex(targetIndex);
            },
            child: Container(
              height: 34,
              constraints: const BoxConstraints(minWidth: 34),
              padding: EdgeInsets.symmetric(horizontal: i == end ? 0 : 12),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: isSelected
                    ? colorScheme.primaryContainer
                    : colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(17),
              ),
              child: Text(
                label,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: isSelected
                      ? colorScheme.onPrimaryContainer
                      : colorScheme.onSurfaceVariant,
                  fontWeight: isSelected ? FontWeight.w700 : null,
                ),
              ),
            ),
          ),
        ),
      );
      i = end + 1;
    }
    return chips;
  }

  Widget? _buildSupersetBanner(
    BuildContext context, {
    required WorkoutLog workout,
    required int entryIndex,
    required WorkoutEntry entry,
    required bool isListLayout,
  }) {
    final sid = entry.supersetId;
    if (sid == null) return null;
    final groupIndices = <int>[];
    for (var i = 0; i < workout.entries.length; i++) {
      if (workout.entries[i].supersetId == sid) {
        groupIndices.add(i);
      }
    }
    if (groupIndices.length < 2) return null;

    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final posInGroup = groupIndices.indexOf(entryIndex) + 1;
    final longestRest = groupIndices
        .map((idx) => workout.entries[idx].restSeconds)
        .reduce(math.max);

    return Card.filled(
      color: colorScheme.secondaryContainer,
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(
          children: <Widget>[
            Icon(Icons.link, size: 18, color: colorScheme.onSecondaryContainer),
            const SizedBox(width: 8),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    isListLayout
                        ? 'Superset $posInGroup / ${groupIndices.length}'
                        : 'Superset · do these back-to-back, rest when done',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSecondaryContainer,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    'Longest rest: ${formatRestLabel(longestRest)}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSecondaryContainer,
                    ),
                  ),
                ],
              ),
            ),
            TextButton(
              style: TextButton.styleFrom(visualDensity: VisualDensity.compact),
              onPressed: () {
                if (groupIndices.length >= 2) {
                  widget.controller.toggleSupersetWithNext(groupIndices.first);
                }
              },
              child: const Text('Unpair'),
            ),
          ],
        ),
      ),
    );
  }

  List<Widget> _buildGroupedSetRows(
    BuildContext context, {
    required int entryIndex,
    required WorkoutEntry entry,
    required String unit,
    required String effortMode,
    required bool swipeEnabled,
    required bool showBarbellPlates,
  }) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final controller = widget.controller;
    final prefs = controller.preferences;
    final hasWarmups = entry.sets.any((s) => s.isWarmup);
    final hasWorking = entry.sets.any((s) => !s.isWarmup);
    var shownWarmupHeader = false;
    var shownWorkingDivider = false;
    var workNum = 0;

    final widgets = <Widget>[];
    for (var setIdx = 0; setIdx < entry.sets.length; setIdx++) {
      final set = entry.sets[setIdx];
      if (set.isWarmup && !shownWarmupHeader) {
        shownWarmupHeader = true;
        widgets.add(
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Text(
              'Warm-up',
              style: theme.textTheme.labelSmall?.copyWith(
                color: colorScheme.tertiary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        );
      } else if (!set.isWarmup &&
          hasWarmups &&
          hasWorking &&
          !shownWorkingDivider) {
        shownWorkingDivider = true;
        widgets.add(
          Padding(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Row(
              children: <Widget>[
                Text(
                  'Working sets',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(width: 8),
                const Expanded(child: Divider(height: 1)),
              ],
            ),
          ),
        );
      }

      if (!set.isWarmup) workNum++;
      final prs = prefs.recordTrophies
          ? (controller.sessionPrs[set.id] ?? const <RecordKind>[])
          : const <RecordKind>[];
      final prevSet = setIdx > 0 ? entry.sets[setIdx - 1] : null;
      final plateHint = showBarbellPlates
          ? _plateHintForSet(set, prevSet, unit)
          : null;

      final row = _StepperSetRow(
        key: ValueKey<String>(set.id),
        setNumber: set.isWarmup ? setIdx + 1 : workNum,
        set: set,
        mode: entry.mode,
        prs: prs,
        effortMode: effortMode,
        plateHint: plateHint,
        autoStartTimer: prefs.timedHoldsAutoStart,
        rateWarmupsToo: prefs.rateWarmupsToo,
        keepTimingAfterTarget: prefs.keepTimingAfterTarget,
        weightDecimals: prefs.weightDecimals,
        onWeightMinus:
            entry.equipment.toLowerCase().contains('dumbbell') &&
                prefs.ownedDumbbells.isNotEmpty
            ? () => controller.updateSet(
                entryIndex,
                setIdx,
                weight: controller.nextDumbbellWeight(
                  set.weight,
                  direction: -1,
                ),
              )
            : null,
        onWeightPlus:
            entry.equipment.toLowerCase().contains('dumbbell') &&
                prefs.ownedDumbbells.isNotEmpty
            ? () => controller.updateSet(
                entryIndex,
                setIdx,
                weight: controller.nextDumbbellWeight(set.weight, direction: 1),
              )
            : null,
        onWeightChanged: (w) =>
            controller.updateSet(entryIndex, setIdx, weight: w),
        onRepsChanged: (r) => controller.updateSet(entryIndex, setIdx, reps: r),
        onDurationChanged: (sec) =>
            controller.updateSet(entryIndex, setIdx, durationSeconds: sec),
        onOpenEffortModal: () => _showEffortModal(context, entryIndex, setIdx),
        onOpenSetMenu: () => _showSetNumberMenu(context, entryIndex, setIdx),
        onUpdateDrops: (drops) =>
            controller.updateSet(entryIndex, setIdx, drops: drops),
        onUpdateClusters: (clusters) =>
            controller.updateSet(entryIndex, setIdx, clusters: clusters),
        onToggleDone: () {
          final earned = controller.toggleSetCompleted(entryIndex, setIdx);
          if (earned.isNotEmpty && prefs.cheerOnRecord) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('New PR on ${entry.exerciseName}!'),
                duration: const Duration(seconds: 2),
              ),
            );
          }
        },
        onDelete: () => controller.removeSet(entryIndex, setIdx),
      );

      if (!swipeEnabled) {
        widgets.add(row);
      } else {
        widgets.add(
          Dismissible(
            key: ValueKey<String>('swipe_${set.id}'),
            background: Container(
              alignment: Alignment.centerLeft,
              padding: const EdgeInsets.only(left: 12),
              color: colorScheme.primaryContainer,
              child: Icon(Icons.copy, color: colorScheme.onPrimaryContainer),
            ),
            secondaryBackground: Container(
              alignment: Alignment.centerRight,
              padding: const EdgeInsets.only(right: 12),
              color: colorScheme.errorContainer,
              child: Icon(
                Icons.delete_outline,
                color: colorScheme.onErrorContainer,
              ),
            ),
            confirmDismiss: (direction) async {
              if (direction == DismissDirection.startToEnd) {
                controller.duplicateSet(entryIndex, setIdx);
                return false;
              }
              controller.removeSet(entryIndex, setIdx);
              return false;
            },
            child: row,
          ),
        );
      }
    }
    return widgets;
  }

  String? _plateHintForSet(ExerciseSet set, ExerciseSet? prevSet, String unit) {
    final prefs = widget.controller.preferences;
    final mode =
        (prefs.liveWidgetConfig['plateLoadingMode'] as String?) ?? 'per_side';
    if (mode == 'off' || set.weight <= prefs.barWeightKg) return null;

    final curMap = widget.controller.analytics.calculatePlatesPerSide(
      targetWeight: set.weight,
      barWeight: prefs.barWeightKg,
      availablePlates: prefs.ownedPlates,
    );
    if (curMap.isEmpty) return null;

    String fmtPlate(double p) => p % 1 == 0 ? '${p.toInt()}' : p.toString();

    if (prevSet != null &&
        prevSet.weight > prefs.barWeightKg &&
        (prevSet.weight - set.weight).abs() >= 0.01) {
      final prevMap = widget.controller.analytics.calculatePlatesPerSide(
        targetWeight: prevSet.weight,
        barWeight: prefs.barWeightKg,
        availablePlates: prefs.ownedPlates,
      );
      final allKeys = <double>{...prevMap.keys, ...curMap.keys}.toList()
        ..sort((a, b) => b.compareTo(a));
      final deltas = <String>[];
      for (final p in allKeys) {
        final diff = (curMap[p] ?? 0) - (prevMap[p] ?? 0);
        if (diff < 0) {
          for (var c = 0; c < -diff; c++) {
            deltas.add('−${fmtPlate(p)}');
          }
        } else if (diff > 0) {
          for (var c = 0; c < diff; c++) {
            deltas.add('+${fmtPlate(p)}');
          }
        }
      }
      if (deltas.isNotEmpty) return deltas.join(' ');
    }

    final parts = <String>[];
    for (final pe in curMap.entries) {
      for (var c = 0; c < pe.value; c++) {
        parts.add(fmtPlate(pe.key));
      }
    }
    return '${parts.join(' + ')} per side (${prefs.barWeightKg.toStringAsFixed(0)} $unit bar)';
  }

  Future<void> _showRestTimeLeftPicker(
    BuildContext context, {
    required int remainingSeconds,
  }) async {
    int selectedMin = (remainingSeconds ~/ 60).clamp(0, 15);
    int selectedSec = (remainingSeconds % 60).clamp(0, 59);
    final minCtrl = FixedExtentScrollController(initialItem: selectedMin);
    final secCtrl = FixedExtentScrollController(initialItem: selectedSec);

    try {
      await showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (sheetCtx) => StatefulBuilder(
          builder: (context, setSheetState) {
            final theme = Theme.of(context);
            return Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        'Time left',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      FilledButton(
                        onPressed: () {
                          final total = (selectedMin * 60) + selectedSec;
                          if (total <= 0) {
                            widget.controller.skipRest();
                          } else {
                            widget.controller.startRest(total);
                          }
                          Navigator.of(sheetCtx).pop();
                        },
                        child: const Text('Done'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    height: 180,
                    child: Row(
                      children: <Widget>[
                        Expanded(
                          child: ListWheelScrollView.useDelegate(
                            controller: minCtrl,
                            itemExtent: 40,
                            physics: const FixedExtentScrollPhysics(),
                            onSelectedItemChanged: (idx) =>
                                setSheetState(() => selectedMin = idx),
                            childDelegate: ListWheelChildBuilderDelegate(
                              childCount: 16,
                              builder: (_, idx) =>
                                  Center(child: Text('$idx min')),
                            ),
                          ),
                        ),
                        Expanded(
                          child: ListWheelScrollView.useDelegate(
                            controller: secCtrl,
                            itemExtent: 40,
                            physics: const FixedExtentScrollPhysics(),
                            onSelectedItemChanged: (idx) =>
                                setSheetState(() => selectedSec = idx),
                            childDelegate: ListWheelChildBuilderDelegate(
                              childCount: 60,
                              builder: (_, idx) =>
                                  Center(child: Text('$idx sec')),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            );
          },
        ),
      );
    } finally {
      minCtrl.dispose();
      secCtrl.dispose();
    }
  }

  Future<void> _showWhatThisSessionHitsModal(
    BuildContext context,
    WorkoutLog workout,
  ) {
    final alreadyWorked = <String, int>{};
    final stillToCome = <String, int>{};
    for (final e in workout.entries) {
      final done = e.sets.where((s) => s.isCompleted).length;
      final remaining = e.sets.where((s) => !s.isCompleted).length;
      if (done > 0) {
        alreadyWorked[e.bodyPart] = (alreadyWorked[e.bodyPart] ?? 0) + done;
      }
      if (remaining > 0) {
        stillToCome[e.bodyPart] = (stillToCome[e.bodyPart] ?? 0) + remaining;
      }
    }

    return showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetCtx) {
        final theme = Theme.of(sheetCtx);
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.78,
          maxChildSize: 0.94,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: <Widget>[
              Text(
                'What this session hits',
                style: theme.textTheme.titleLarge?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 16),
              Text(
                'Already worked',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              if (alreadyWorked.isEmpty)
                const Text('No sets completed yet.')
              else
                BodyMapWidget(
                  weeklySetsByBodyPart: alreadyWorked,
                  showHeader: false,
                ),
              const SizedBox(height: 20),
              Text(
                'Still to come',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              if (stillToCome.isEmpty)
                const Text('All sets completed!')
              else
                BodyMapWidget(
                  weeklySetsByBodyPart: stillToCome,
                  showHeader: false,
                ),
            ],
          ),
        );
      },
    );
  }

  Future<void> _showEffortModal(
    BuildContext context,
    int entryIndex,
    int setIndex,
  ) async {
    final controller = widget.controller;
    final effortMode = controller.preferences.effortMode;
    final set = controller.activeWorkout!.entries[entryIndex].sets[setIndex];

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) {
        final theme = Theme.of(sheetCtx);
        final colorScheme = theme.colorScheme;
        final levels = <({String label, String sub, int rir, double rpe})>[
          (label: '0', sub: 'Failure · couldn\'t do 1 more', rir: 0, rpe: 10),
          (label: '0.5', sub: 'Maybe ½ rep left', rir: 0, rpe: 9.5),
          (label: '1', sub: '1 rep in reserve', rir: 1, rpe: 9),
          (label: '2', sub: '2 reps in reserve', rir: 2, rpe: 8),
          (label: '3', sub: '3 reps in reserve', rir: 3, rpe: 7),
          (label: '4+', sub: '4 or more reps left', rir: 4, rpe: 6),
        ];

        return ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: <Widget>[
            Text(
              'How hard was that set?',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            ...levels.map((lvl) {
              final title = effortMode == 'rpe'
                  ? 'RPE ${lvl.rpe % 1 == 0 ? lvl.rpe.toInt() : lvl.rpe}'
                  : '${lvl.label} RIR';
              final selected = effortMode == 'rpe'
                  ? set.rpe == lvl.rpe
                  : (lvl.label == '0.5'
                        ? set.rir == 0 && set.rpe == 9.5
                        : set.rir == lvl.rir && set.rpe != 9.5);
              return Card(
                margin: const EdgeInsets.only(bottom: 6),
                child: ListTile(
                  title: Text(title),
                  subtitle: Text(lvl.sub),
                  trailing: selected
                      ? Icon(Icons.check, color: colorScheme.primary)
                      : null,
                  onTap: () {
                    controller.updateSet(
                      entryIndex,
                      setIndex,
                      rir: lvl.rir,
                      rpe: lvl.rpe,
                    );
                    Navigator.of(sheetCtx).pop();
                  },
                ),
              );
            }),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                TextButton(
                  onPressed: () async {
                    Navigator.of(sheetCtx).pop();
                    final ctrl = TextEditingController();
                    final val = await showDialog<int>(
                      context: context,
                      builder: (dCtx) => AlertDialog(
                        title: Text(
                          effortMode == 'rpe' ? 'Exact RPE' : 'Exact RIR',
                        ),
                        content: TextField(
                          controller: ctrl,
                          keyboardType: TextInputType.number,
                          autofocus: true,
                          decoration: const InputDecoration(
                            border: OutlineInputBorder(),
                          ),
                        ),
                        actions: <Widget>[
                          TextButton(
                            onPressed: () => Navigator.of(dCtx).pop(),
                            child: const Text('Cancel'),
                          ),
                          FilledButton(
                            onPressed: () => Navigator.of(
                              dCtx,
                            ).pop(int.tryParse(ctrl.text.trim())),
                            child: const Text('Save'),
                          ),
                        ],
                      ),
                    );
                    ctrl.dispose();
                    if (val != null && val >= 0) {
                      controller.updateSet(
                        entryIndex,
                        setIndex,
                        rir: effortMode == 'rir' ? val : null,
                        rpe: effortMode == 'rpe' ? val.toDouble() : null,
                      );
                    }
                  },
                  child: Text(effortMode == 'rpe' ? 'Exact RPE' : 'Exact RIR'),
                ),
                TextButton(
                  onPressed: () {
                    controller.updateSet(
                      entryIndex,
                      setIndex,
                      rir: -1,
                      rpe: -1,
                    );
                    Navigator.of(sheetCtx).pop();
                  },
                  child: const Text('Clear rating'),
                ),
              ],
            ),
          ],
        );
      },
    );
  }

  Future<void> _showSetNumberMenu(
    BuildContext context,
    int entryIndex,
    int setIndex,
  ) async {
    final controller = widget.controller;
    final set = controller.activeWorkout!.entries[entryIndex].sets[setIndex];

    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetCtx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: <Widget>[
          Text(
            set.isWarmup
                ? 'Warm-up set options'
                : 'Set ${setIndex + 1} options',
            style: Theme.of(
              sheetCtx,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          ListTile(
            leading: const Icon(Icons.bolt_outlined),
            title: const Text('Taken to failure'),
            trailing: Switch(
              value: set.isFailure,
              onChanged: (v) {
                controller.updateSet(entryIndex, setIndex, isFailure: v);
                Navigator.of(sheetCtx).pop();
              },
            ),
            onTap: () {
              controller.updateSet(
                entryIndex,
                setIndex,
                isFailure: !set.isFailure,
              );
              Navigator.of(sheetCtx).pop();
            },
          ),
          ListTile(
            leading: const Icon(Icons.trending_down),
            title: const Text('Drop set (+ Drop)'),
            onTap: () {
              controller.addDropToSet(
                entryIndex,
                setIndex,
                SetDrop(
                  weight: (set.weight * 0.8).clamp(0, 9999).roundToDouble(),
                  reps: set.reps > 0 ? set.reps : 8,
                ),
              );
              Navigator.of(sheetCtx).pop();
            },
          ),
          ListTile(
            leading: const Icon(Icons.flash_on_outlined),
            title: const Text('Rest-pause burst (+ Burst)'),
            onTap: () {
              controller.addClusterToSet(
                entryIndex,
                setIndex,
                SetCluster(
                  reps: 4,
                  restSeconds: controller.preferences.restPauseSeconds,
                ),
              );
              Navigator.of(sheetCtx).pop();
            },
          ),
          ListTile(
            leading: const Icon(Icons.copy_outlined),
            title: const Text('Copy this set'),
            onTap: () {
              controller.duplicateSet(entryIndex, setIndex);
              Navigator.of(sheetCtx).pop();
            },
          ),
          ListTile(
            leading: const Icon(Icons.sticky_note_2_outlined),
            title: const Text('Note'),
            subtitle: (set.note?.isNotEmpty ?? false) ? Text(set.note!) : null,
            onTap: () async {
              Navigator.of(sheetCtx).pop();
              final ctrl = TextEditingController(text: set.note ?? '');
              final saved = await showDialog<String>(
                context: context,
                builder: (dCtx) => AlertDialog(
                  title: const Text('Set note'),
                  content: TextField(
                    controller: ctrl,
                    autofocus: true,
                    decoration: const InputDecoration(
                      hintText: 'Add a note for this set...',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  actions: <Widget>[
                    TextButton(
                      onPressed: () => Navigator.of(dCtx).pop(),
                      child: const Text('Cancel'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(dCtx).pop(ctrl.text.trim()),
                      child: const Text('Save'),
                    ),
                  ],
                ),
              );
              ctrl.dispose();
              if (saved != null) {
                controller.updateSet(entryIndex, setIndex, note: saved);
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.wb_twilight_outlined),
            title: Text(set.isWarmup ? 'Make working set' : 'Make warm-up'),
            onTap: () {
              controller.updateSet(
                entryIndex,
                setIndex,
                isWarmup: !set.isWarmup,
              );
              Navigator.of(sheetCtx).pop();
            },
          ),
          ListTile(
            leading: const Icon(Icons.speed_outlined),
            title: const Text('Tempo'),
            subtitle: (set.tempo?.isNotEmpty ?? false)
                ? Text(set.tempo!)
                : null,
            onTap: () async {
              Navigator.of(sheetCtx).pop();
              final ctrl = TextEditingController(text: set.tempo ?? '3-1-1-0');
              final saved = await showDialog<String>(
                context: context,
                builder: (dCtx) => AlertDialog(
                  title: const Text('Tempo (e.g. 3-1-1-0)'),
                  content: TextField(
                    controller: ctrl,
                    autofocus: true,
                    decoration: const InputDecoration(
                      border: OutlineInputBorder(),
                    ),
                  ),
                  actions: <Widget>[
                    TextButton(
                      onPressed: () => Navigator.of(dCtx).pop(''),
                      child: const Text('Clear'),
                    ),
                    FilledButton(
                      onPressed: () => Navigator.of(dCtx).pop(ctrl.text.trim()),
                      child: const Text('Save'),
                    ),
                  ],
                ),
              );
              ctrl.dispose();
              if (saved != null) {
                controller.updateSet(entryIndex, setIndex, tempo: saved);
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.timer_outlined),
            title: const Text('Rest after this set'),
            subtitle: set.restOverrideSeconds != null
                ? Text(formatRestLabel(set.restOverrideSeconds!))
                : null,
            onTap: () async {
              Navigator.of(sheetCtx).pop();
              final picked = await showDialog<int?>(
                context: context,
                builder: (dCtx) => SimpleDialog(
                  title: const Text('Rest after this set'),
                  children: <Widget>[
                    for (final sec in <int>[30, 60, 90, 120, 180])
                      SimpleDialogOption(
                        onPressed: () => Navigator.of(dCtx).pop(sec),
                        child: Text(formatRestLabel(sec)),
                      ),
                    SimpleDialogOption(
                      onPressed: () => Navigator.of(dCtx).pop(-1),
                      child: const Text('Use exercise default'),
                    ),
                  ],
                ),
              );
              if (picked == -1) {
                controller.updateSet(
                  entryIndex,
                  setIndex,
                  clearRestOverride: true,
                );
              } else if (picked != null && picked > 0) {
                controller.updateSet(
                  entryIndex,
                  setIndex,
                  restOverrideSeconds: picked,
                );
              }
            },
          ),
          ListTile(
            leading: const Icon(Icons.palette_outlined),
            title: const Text('Colour tag'),
            trailing: Wrap(
              spacing: 6,
              children: <String>['red', 'orange', 'green', 'blue', 'purple']
                  .map((tag) {
                    final c = _colourTagColor(
                      tag,
                      Theme.of(sheetCtx).colorScheme,
                    )!;
                    final selected = set.colourTag == tag;
                    return InkWell(
                      onTap: () {
                        controller.updateSet(
                          entryIndex,
                          setIndex,
                          colourTag: selected ? null : tag,
                          clearColourTag: selected,
                        );
                        Navigator.of(sheetCtx).pop();
                      },
                      child: CircleAvatar(
                        radius: 10,
                        backgroundColor: c,
                        child: selected
                            ? const Icon(
                                Icons.check,
                                size: 12,
                                color: Colors.white,
                              )
                            : null,
                      ),
                    );
                  })
                  .toList(),
            ),
          ),
          ListTile(
            leading: Icon(
              Icons.delete_outline,
              color: Theme.of(sheetCtx).colorScheme.error,
            ),
            title: Text(
              'Remove this set',
              style: TextStyle(color: Theme.of(sheetCtx).colorScheme.error),
            ),
            onTap: () {
              controller.removeSet(entryIndex, setIndex);
              Navigator.of(sheetCtx).pop();
            },
          ),
        ],
      ),
    );
  }

  void _showCompactHowToDoIt(BuildContext context, WorkoutEntry entry) {
    final ex = widget.controller.exercises
        .where((e) => e.id == entry.exerciseId)
        .firstOrNull;
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (sheetCtx) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: <Widget>[
          Text(
            entry.exerciseName,
            style: Theme.of(
              sheetCtx,
            ).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 12),
          ExerciseAnimationView(
            exerciseId: entry.exerciseId,
            controller: widget.controller,
            height: 200,
          ),
          const SizedBox(height: 12),
          if (ex == null || ex.instructions.isEmpty)
            const Text(
              'Focus on controlled eccentric tempo and full range of motion.',
            )
          else
            ...ex.instructions.asMap().entries.map(
              (s) => Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Text('${s.key + 1}. ${s.value}'),
              ),
            ),
        ],
      ),
    );
  }
}
