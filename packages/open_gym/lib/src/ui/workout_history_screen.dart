import 'package:flutter/material.dart';
import 'package:health_keepr/health_keepr.dart';
import 'package:share_plus/share_plus.dart';

import '../models/exercise.dart';
import '../models/exercise_set.dart';
import '../models/workout_log.dart';
import '../models/workout_template.dart';
import '../state/open_gym_controller.dart';
import 'active_workout_screen.dart';
import 'progress_photos_screen.dart';
import 'widgets/performance_report_pdf.dart';

/// Displays completed workout logs, summary volume stats, personal records,
/// past-workout backfilling, free-text workout parsing, and full session
/// detail actions.
class WorkoutHistoryScreen extends StatelessWidget {
  const WorkoutHistoryScreen({super.key, required this.controller});

  final OpenGymController controller;

  String _formatDuration(int totalSeconds) {
    final minutes = totalSeconds ~/ 60;
    final seconds = totalSeconds % 60;
    if (minutes >= 60) {
      final h = minutes ~/ 60;
      final m = minutes % 60;
      return '${h}h ${m}m';
    }
    return '${minutes}m ${seconds}s';
  }

  String _formatDate(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return iso;
    final m = dt.month.toString().padLeft(2, '0');
    final d = dt.day.toString().padLeft(2, '0');
    return '${dt.year}-$m-$d';
  }

  String _formatTime(String iso) {
    final dt = DateTime.tryParse(iso)?.toLocal();
    if (dt == null) return '';
    return '${dt.hour.toString().padLeft(2, '0')}:${dt.minute.toString().padLeft(2, '0')}';
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final unit = controller.preferences.weightUnit;
        final history = controller.history;
        final prs = controller.allPersonalRecords;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => _showLogPastWorkoutDialog(context),
                    icon: const Icon(Icons.add_circle_outline),
                    label: const Text('Log a past workout'),
                  ),
                ),
                const SizedBox(width: 8),
                IconButton.filledTonal(
                  tooltip: 'Performance report (PDF)',
                  icon: const Icon(Icons.picture_as_pdf_outlined),
                  onPressed: () =>
                      PerformanceReportPdf.showRangeDialog(context, controller),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              children: <Widget>[
                Expanded(
                  child: _StatCard(
                    label: 'Workouts',
                    value: '${history.length}',
                    icon: Icons.event_available_rounded,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: _StatCard(
                    label: 'Total Volume',
                    value:
                        '${controller.totalLifetimeVolume.toStringAsFixed(0)} $unit',
                    icon: Icons.bar_chart_rounded,
                  ),
                ),
              ],
            ),
            if (prs.isNotEmpty) ...<Widget>[
              const SizedBox(height: 16),
              Text('Personal Records', style: theme.textTheme.titleMedium),
              const SizedBox(height: 8),
              Card(
                child: Column(
                  children: prs.take(5).map((pr) {
                    return ListTile(
                      leading: Icon(
                        Icons.emoji_events_rounded,
                        color: colorScheme.primary,
                      ),
                      title: Text(pr.exerciseName),
                      subtitle: Text(
                        'Best 1RM: ${pr.bestE1RM.toStringAsFixed(1)} $unit',
                      ),
                      trailing: Text(
                        '${pr.bestWeight.toStringAsFixed(1)} $unit',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text('Recent Sessions', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            if (history.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Center(
                    child: Text(
                      'Complete your first workout to see history here.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                ),
              )
            else
              ...history.map((log) {
                return Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    title: Text(log.title),
                    subtitle: Text(
                      '${_formatDate(log.startedAt)} • '
                      '${_formatDuration(log.durationSeconds)} • '
                      '${log.completedSetsCount} sets • '
                      '${log.totalVolume.toStringAsFixed(0)} $unit',
                    ),
                    trailing: IconButton(
                      tooltip: 'Delete log',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () => controller.deleteWorkoutLog(log.id),
                    ),
                    onTap: () => _showLogDetails(context, log),
                  ),
                );
              }),
          ],
        );
      },
    );
  }

  // ── Log a Past Workout & Free-Text Parser ────────────────────────────────

  Future<void> _savePastWorkoutWithConflictCheck(
    BuildContext context,
    WorkoutLog newLog,
  ) async {
    final newStart = DateTime.tryParse(newLog.startedAt)?.toLocal();
    final newEnd = newStart?.add(Duration(seconds: newLog.durationSeconds));

    WorkoutLog? conflict;
    if (newStart != null && newEnd != null) {
      for (final existing in controller.history) {
        final exStart = DateTime.tryParse(existing.startedAt)?.toLocal();
        if (exStart == null) continue;
        final exEnd = exStart.add(
          Duration(
            seconds: existing.durationSeconds > 0
                ? existing.durationSeconds
                : 3600,
          ),
        );
        final sameDay =
            exStart.year == newStart.year &&
            exStart.month == newStart.month &&
            exStart.day == newStart.day;
        final overlaps =
            exStart.isBefore(newEnd) && exEnd.isAfter(newStart);
        if (sameDay && overlaps) {
          conflict = existing;
          break;
        }
      }
    }

    if (conflict != null && context.mounted) {
      final choice = await showDialog<String>(
        context: context,
        builder: (dialogCtx) => AlertDialog(
          title: const Text('Workout conflict'),
          content: Text(
            '"${conflict!.title}" is already logged on '
            '${_formatDate(conflict.startedAt)} at ${_formatTime(conflict.startedAt)}.\n\n'
            'What would you like to do?',
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop('cancel'),
              child: const Text('Cancel'),
            ),
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop('keep'),
              child: const Text('Keep both'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogCtx).pop('replace'),
              child: const Text('Replace'),
            ),
          ],
        ),
      );
      if (choice == null || choice == 'cancel') return;
      if (choice == 'replace') {
        await controller.deleteWorkoutLog(conflict.id);
      }
    }

    await controller.logPastWorkout(newLog);
  }

  Future<void> _showLogPastWorkoutDialog(BuildContext context) async {
    final now = DateTime.now();
    var selectedDate = DateTime(now.year, now.month, now.day);
    var selectedTime = TimeOfDay.fromDateTime(now);
    final durationCtrl = TextEditingController(text: '45');
    String? selectedTemplateId;

    final result = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) {
          final templates = controller.templates;
          return AlertDialog(
            title: const Text('Log a past workout'),
            content: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.calendar_today, size: 16),
                          label: Text(
                            '${selectedDate.year}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}',
                          ),
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: dialogCtx,
                              initialDate: selectedDate,
                              firstDate: DateTime(2015),
                              lastDate: now.add(const Duration(days: 1)),
                            );
                            if (picked != null) {
                              setDialogState(() => selectedDate = picked);
                            }
                          },
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton.icon(
                          icon: const Icon(Icons.access_time, size: 16),
                          label: Text(selectedTime.format(dialogCtx)),
                          onPressed: () async {
                            final picked = await showTimePicker(
                              context: dialogCtx,
                              initialTime: selectedTime,
                            );
                            if (picked != null) {
                              setDialogState(() => selectedTime = picked);
                            }
                          },
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: durationCtrl,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Duration (minutes)',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String?>(
                    initialValue: selectedTemplateId,
                    decoration: const InputDecoration(
                      labelText: 'Routine or Freestyle',
                      border: OutlineInputBorder(),
                      isDense: true,
                    ),
                    items: <DropdownMenuItem<String?>>[
                      const DropdownMenuItem<String?>(
                        value: null,
                        child: Text('Freestyle'),
                      ),
                      ...templates.map(
                        (t) => DropdownMenuItem<String?>(
                          value: t.id,
                          child: Text(t.name),
                        ),
                      ),
                    ],
                    onChanged: (v) =>
                        setDialogState(() => selectedTemplateId = v),
                  ),
                  const SizedBox(height: 10),
                  TextButton.icon(
                    onPressed: () => Navigator.of(dialogCtx).pop('type'),
                    icon: const Icon(Icons.edit_note),
                    label: const Text('Type it out instead'),
                  ),
                ],
              ),
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop('cancel'),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogCtx).pop('save'),
                child: const Text('Save'),
              ),
            ],
          );
        },
      ),
    );

    if (result == 'type' && context.mounted) {
      await _showTypeWorkoutDialog(context);
      return;
    }
    if (result != 'save' || !context.mounted) return;

    final startLocal = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      selectedTime.hour,
      selectedTime.minute,
    );
    final mins = int.tryParse(durationCtrl.text.trim()) ?? 45;
    final durSec = (mins.clamp(1, 600)) * 60;
    final finishLocal = startLocal.add(Duration(seconds: durSec));

    WorkoutTemplate? tpl;
    if (selectedTemplateId != null) {
      tpl = controller.templates
          .where((t) => t.id == selectedTemplateId)
          .firstOrNull;
    }

    final entries = tpl != null
        ? tpl.entries
              .map(
                (te) => WorkoutEntry(
                  exerciseId: te.exerciseId,
                  exerciseName: te.exerciseName,
                  bodyPart: te.bodyPart,
                  equipment: te.equipment,
                  mode: te.mode,
                  restSeconds: te.restSeconds,
                  sets: List<ExerciseSet>.generate(
                    te.targetSets,
                    (_) => ExerciseSet.create(
                      weight: te.defaultWeight,
                      reps: te.targetReps,
                      isCompleted: true,
                    ),
                  ),
                ),
              )
              .toList()
        : const <WorkoutEntry>[];

    final log = WorkoutLog(
      id: HealthRecordMetadata.generateId(),
      templateId: tpl?.id,
      title: tpl?.name ?? 'Freestyle Workout',
      startedAt: startLocal.toUtc().toIso8601String(),
      finishedAt: finishLocal.toUtc().toIso8601String(),
      durationSeconds: durSec,
      entries: entries,
      updatedAt: HealthRecordMetadata.nowUtcIso(),
    );

    await _savePastWorkoutWithConflictCheck(context, log);
  }

  Future<void> _showTypeWorkoutDialog(BuildContext context) async {
    final now = DateTime.now();
    var selectedDate = DateTime(now.year, now.month, now.day);
    final titleCtrl = TextEditingController(text: 'Quick Workout');
    final durationCtrl = TextEditingController(text: '45');
    final textCtrl = TextEditingController();

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setDialogState) => AlertDialog(
          title: const Text('Type a workout'),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Workout title',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: dialogCtx,
                            initialDate: selectedDate,
                            firstDate: DateTime(2015),
                            lastDate: now.add(const Duration(days: 1)),
                          );
                          if (picked != null) {
                            setDialogState(() => selectedDate = picked);
                          }
                        },
                        child: Text(
                          '${selectedDate.year}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: durationCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Mins',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: textCtrl,
                  maxLines: 6,
                  decoration: const InputDecoration(
                    labelText: 'Exercises (one per line)',
                    hintText:
                        'Bench Press 3x8 @ 80kg\nBarbell Row 3x10 @ 60kg',
                    border: OutlineInputBorder(),
                  ),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (textCtrl.text.trim().isEmpty) return;
                Navigator.of(dialogCtx).pop(true);
              },
              child: const Text('Parse & Save'),
            ),
          ],
        ),
      ),
    );

    if (confirmed != true || !context.mounted) return;
    final startLocal = DateTime(
      selectedDate.year,
      selectedDate.month,
      selectedDate.day,
      now.hour,
      now.minute,
    );
    final mins = int.tryParse(durationCtrl.text.trim()) ?? 45;
    final durSec = (mins.clamp(1, 600)) * 60;
    final parsed = controller.parseTypedWorkout(
      textCtrl.text,
      title: titleCtrl.text.trim().isEmpty
          ? 'Quick Workout'
          : titleCtrl.text.trim(),
      startedAt: startLocal,
    );
    final withDuration = parsed.copyWith(
      durationSeconds: durSec,
      finishedAt: startLocal
          .add(Duration(seconds: durSec))
          .toUtc()
          .toIso8601String(),
    );
    await _savePastWorkoutWithConflictCheck(context, withDuration);
  }

  // ── Saved Workout Detail Sheet & Actions ─────────────────────────────────

  void _showLogDetails(BuildContext context, WorkoutLog log) {
    final unit = controller.preferences.weightUnit;
    showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (sheetContext) {
        final theme = Theme.of(sheetContext);
        final colorScheme = theme.colorScheme;
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.72,
          minChildSize: 0.4,
          maxChildSize: 0.94,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(log.title, style: theme.textTheme.headlineSmall),
                        const SizedBox(height: 4),
                        Text(
                          '${_formatDate(log.startedAt)} ${_formatTime(log.startedAt)} • '
                          '${_formatDuration(log.durationSeconds)} • '
                          '${log.totalVolume.toStringAsFixed(0)} $unit volume',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    tooltip: 'Workout options',
                    icon: const Icon(Icons.more_horiz),
                    onSelected: (action) async {
                      Navigator.of(sheetContext).pop();
                      await _handleWorkoutMenuAction(context, log, action);
                    },
                    itemBuilder: (_) => const <PopupMenuEntry<String>>[
                      PopupMenuItem<String>(
                        value: 'datetime',
                        child: Text('Change date & time'),
                      ),
                      PopupMenuItem<String>(
                        value: 'duration',
                        child: Text('Change duration'),
                      ),
                      PopupMenuItem<String>(
                        value: 'routine',
                        child: Text('Save as routine'),
                      ),
                      PopupMenuItem<String>(
                        value: 'share_text',
                        child: Text('Share as text'),
                      ),
                      PopupMenuItem<String>(
                        value: 'save_pdf',
                        child: Text('Save as PDF'),
                      ),
                      PopupMenuDivider(),
                      PopupMenuItem<String>(
                        value: 'delete',
                        child: Text('Delete workout'),
                      ),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: <Widget>[
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _showEditWorkoutDialog(context, log);
                    },
                    icon: const Icon(Icons.edit_outlined, size: 18),
                    label: const Text('Edit workout'),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _repeatToday(context, log);
                    },
                    icon: const Icon(Icons.replay, size: 18),
                    label: const Text('Repeat today'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) =>
                              ProgressPhotosScreen(controller: controller),
                        ),
                      );
                    },
                    icon: const Icon(Icons.photo_library_outlined, size: 18),
                    label: const Text('Photos & videos'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Navigator.of(sheetContext).pop();
                      _showSessionNoteDialog(context, log);
                    },
                    icon: const Icon(Icons.note_alt_outlined, size: 18),
                    label: const Text('Session note'),
                  ),
                ],
              ),
              if (log.notes != null &&
                  log.notes!.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    log.notes!.trim(),
                    style: theme.textTheme.bodySmall,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              ...log.entries.map((entry) {
                final completed =
                    entry.sets.where((s) => s.isCompleted).toList();
                return Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      Text(
                        entry.exerciseName,
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      const SizedBox(height: 4),
                      ...completed.asMap().entries.map((item) {
                        final set = item.value;
                        return Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Text(
                              'Set ${item.key + 1}: ${set.weight} $unit × ${set.reps} reps'
                              '${set.isWarmup ? ' (Warm-up)' : ''}',
                            ),
                            for (var d = 0; d < set.drops.length; d++)
                              Padding(
                                padding: const EdgeInsets.only(left: 16, top: 2),
                                child: Text(
                                  '↳ Drop ${d + 1}: ${set.drops[d].weight} $unit × ${set.drops[d].reps} reps',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                            for (var c = 0; c < set.clusters.length; c++)
                              Padding(
                                padding: const EdgeInsets.only(left: 16, top: 2),
                                child: Text(
                                  '↳ Burst ${c + 1}: ${set.clusters[c].reps} reps (${set.clusters[c].restSeconds}s rest)',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: colorScheme.onSurfaceVariant,
                                  ),
                                ),
                              ),
                          ],
                        );
                      }),
                    ],
                  ),
                );
              }),
            ],
          ),
        );
      },
    );
  }

  Future<void> _handleWorkoutMenuAction(
    BuildContext context,
    WorkoutLog log,
    String action,
  ) async {
    final unit = controller.preferences.weightUnit;
    switch (action) {
      case 'datetime':
        await _changeDateTime(context, log);
      case 'duration':
        await _changeDuration(context, log);
      case 'routine':
        await controller.createRoutineFromWorkoutLog(log);
        if (context.mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            SnackBar(content: Text('Saved "${log.title}" as routine')),
          );
        }
      case 'share_text':
        final buf = StringBuffer()
          ..writeln('${log.title} (${_formatDate(log.startedAt)})')
          ..writeln(
            '${_formatDuration(log.durationSeconds)} • ${log.completedSetsCount} sets • ${log.totalVolume.toStringAsFixed(0)} $unit',
          )
          ..writeln();
        for (final entry in log.entries) {
          buf.writeln(entry.exerciseName);
          for (var i = 0; i < entry.sets.length; i++) {
            final s = entry.sets[i];
            if (!s.isCompleted) continue;
            buf.writeln('  Set ${i + 1}: ${s.weight} $unit x ${s.reps}');
          }
        }
        await SharePlus.instance.share(ShareParams(text: buf.toString()));
      case 'save_pdf':
        await PerformanceReportPdf.shareSingleWorkoutPdf(log, unit: unit);
      case 'delete':
        final confirm = await showDialog<bool>(
          context: context,
          builder: (dialogCtx) => AlertDialog(
            title: const Text('Delete workout?'),
            content: Text('Remove "${log.title}" from history?'),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton(
                onPressed: () => Navigator.of(dialogCtx).pop(true),
                child: const Text('Delete'),
              ),
            ],
          ),
        );
        if (confirm == true) {
          await controller.deleteWorkoutLog(log.id);
        }
    }
  }

  Future<void> _changeDateTime(BuildContext context, WorkoutLog log) async {
    final initial = DateTime.tryParse(log.startedAt)?.toLocal() ?? DateTime.now();
    final date = await showDatePicker(
      context: context,
      initialDate: initial,
      firstDate: DateTime(2015),
      lastDate: DateTime.now().add(const Duration(days: 1)),
    );
    if (date == null || !context.mounted) return;
    final time = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.fromDateTime(initial),
    );
    if (time == null) return;

    final newStart = DateTime(
      date.year,
      date.month,
      date.day,
      time.hour,
      time.minute,
    );
    final newFinish = newStart.add(Duration(seconds: log.durationSeconds));
    final updated = WorkoutLog(
      id: log.id,
      templateId: log.templateId,
      title: log.title,
      startedAt: newStart.toUtc().toIso8601String(),
      finishedAt: newFinish.toUtc().toIso8601String(),
      durationSeconds: log.durationSeconds,
      entries: log.entries,
      notes: log.notes,
      countForProgression: log.countForProgression,
      healthConnectId: log.healthConnectId,
      caloriesKcal: log.caloriesKcal,
      avgHeartRateBpm: log.avgHeartRateBpm,
      maxHeartRateBpm: log.maxHeartRateBpm,
      updatedAt: HealthRecordMetadata.nowUtcIso(),
    );
    await controller.updateSavedWorkout(updated);
  }

  Future<void> _changeDuration(BuildContext context, WorkoutLog log) async {
    final ctrl = TextEditingController(
      text: (log.durationSeconds ~/ 60).clamp(1, 600).toString(),
    );
    final saved = await showDialog<int>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Change duration'),
        content: TextField(
          controller: ctrl,
          keyboardType: TextInputType.number,
          decoration: const InputDecoration(
            labelText: 'Duration (minutes)',
            border: OutlineInputBorder(),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final mins = int.tryParse(ctrl.text.trim());
              if (mins == null || mins <= 0) return;
              Navigator.of(dialogCtx).pop(mins * 60);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved != null) {
      await controller.updateSavedWorkout(log.copyWith(durationSeconds: saved));
    }
  }

  Future<void> _showSessionNoteDialog(
    BuildContext context,
    WorkoutLog log,
  ) async {
    final ctrl = TextEditingController(text: log.notes ?? '');
    final saved = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Session note'),
        content: TextField(
          controller: ctrl,
          maxLines: 4,
          decoration: const InputDecoration(
            hintText: 'How did the session feel?',
            border: OutlineInputBorder(),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(dialogCtx).pop(ctrl.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (saved != null) {
      await controller.updateSavedWorkout(log.copyWith(notes: saved));
    }
  }

  Future<void> _showEditWorkoutDialog(
    BuildContext context,
    WorkoutLog log,
  ) async {
    final titleCtrl = TextEditingController(text: log.title);
    final weightCtrls = <String, TextEditingController>{};
    final repCtrls = <String, TextEditingController>{};

    for (var ei = 0; ei < log.entries.length; ei++) {
      for (var si = 0; si < log.entries[ei].sets.length; si++) {
        final s = log.entries[ei].sets[si];
        final key = '$ei-$si';
        weightCtrls[key] = TextEditingController(text: s.weight.toString());
        repCtrls[key] = TextEditingController(text: s.reps.toString());
      }
    }

    final saved = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: const Text('Edit workout'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TextField(
                  controller: titleCtrl,
                  decoration: const InputDecoration(
                    labelText: 'Title',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 12),
                for (var ei = 0; ei < log.entries.length; ei++) ...<Widget>[
                  Text(
                    log.entries[ei].exerciseName,
                    style: Theme.of(dialogCtx).textTheme.titleSmall,
                  ),
                  const SizedBox(height: 6),
                  for (var si = 0; si < log.entries[ei].sets.length; si++)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 6),
                      child: Row(
                        children: <Widget>[
                          Text('S${si + 1}'),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: weightCtrls['$ei-$si'],
                              keyboardType:
                                  const TextInputType.numberWithOptions(
                                    decimal: true,
                                  ),
                              decoration: const InputDecoration(
                                labelText: 'Weight',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: TextField(
                              controller: repCtrls['$ei-$si'],
                              keyboardType: TextInputType.number,
                              decoration: const InputDecoration(
                                labelText: 'Reps',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 8),
                ],
              ],
            ),
          ),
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
    );

    if (saved != true) return;
    final nextEntries = <WorkoutEntry>[];
    for (var ei = 0; ei < log.entries.length; ei++) {
      final entry = log.entries[ei];
      final nextSets = <ExerciseSet>[];
      for (var si = 0; si < entry.sets.length; si++) {
        final s = entry.sets[si];
        final key = '$ei-$si';
        final w =
            double.tryParse(weightCtrls[key]!.text.replaceAll(',', '.')) ??
            s.weight;
        final r = int.tryParse(repCtrls[key]!.text.trim()) ?? s.reps;
        nextSets.add(s.copyWith(weight: w, reps: r));
      }
      nextEntries.add(entry.copyWith(sets: nextSets));
    }

    await controller.updateSavedWorkout(
      log.copyWith(
        title: titleCtrl.text.trim().isEmpty
            ? log.title
            : titleCtrl.text.trim(),
        entries: nextEntries,
      ),
    );
  }

  void _repeatToday(BuildContext context, WorkoutLog log) {
    final tpl = log.templateId != null
        ? controller.templates
              .where((t) => t.id == log.templateId)
              .firstOrNull
        : null;
    if (tpl != null) {
      controller.startFromTemplate(tpl);
    } else {
      controller.startEmptyWorkout(title: log.title);
      for (final entry in log.entries) {
        final ex =
            controller.exercises
                .where((e) => e.id == entry.exerciseId)
                .firstOrNull ??
            Exercise.create(
              id: entry.exerciseId,
              name: entry.exerciseName,
              bodyPart: entry.bodyPart,
              equipment: entry.equipment,
              target: entry.bodyPart,
            );
        controller.addExerciseToActiveWorkout(ex);
      }
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        settings: const RouteSettings(name: ActiveWorkoutScreen.routeName),
        builder: (_) => ActiveWorkoutScreen(controller: controller),
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  const _StatCard({
    required this.label,
    required this.value,
    required this.icon,
  });

  final String label;
  final String value;
  final IconData icon;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            Icon(icon, color: colorScheme.primary),
            const SizedBox(height: 8),
            Text(
              value,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            Text(
              label,
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
