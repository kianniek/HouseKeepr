import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../cubits/task_cubit.dart';
import '../../../../../models/task.dart';
import '../../../../../services/app_haptics.dart';
import '../../../../../services/task_rescheduler.dart';
import '../../../../common/widgets/undo_toast.dart';
import '../../utils/task_date_utils.dart';

class _RepeatConfig {
  final int interval;
  final String unit;
  const _RepeatConfig(this.interval, this.unit);
}

_RepeatConfig _parseRepeatRule(String? rule) {
  final raw = (rule ?? '').toLowerCase().trim();
  if (raw.startsWith('every:')) {
    final parts = raw.split(':');
    if (parts.length >= 3) {
      final interval = int.tryParse(parts[1]) ?? 1;
      final unit = parts[2];
      return _RepeatConfig(interval < 1 ? 1 : interval, unit);
    }
  }
  switch (raw) {
    case 'daily':
    case 'day':
    case '':
      return const _RepeatConfig(1, 'day');
    case 'weekly':
    case 'week':
      return const _RepeatConfig(1, 'week');
    case 'monthly':
    case 'month':
      return const _RepeatConfig(1, 'month');
    default:
      return const _RepeatConfig(1, 'day');
  }
}

Future<void> showTaskSnoozeSheet(BuildContext context, Task t) async {
  final cubit = context.read<TaskCubit>();
  final now = DateTime.now().toUtc();
  final today = DateTime.utc(now.year, now.month, now.day);
  final tomorrow = today.add(const Duration(days: 1));
  final daysUntilSat = (DateTime.saturday - today.weekday) % 7;
  final thisWeekend = today.add(
    Duration(days: daysUntilSat == 0 ? 1 : daysUntilSat),
  );
  final cfg = _parseRepeatRule(t.repeatRule);
  final DateTime nextCycle;
  if (t.isRepeating) {
    if (cfg.unit == 'month') {
      nextCycle = DateTime.utc(
        today.year,
        today.month + cfg.interval,
        today.day,
      );
    } else if (cfg.unit == 'week') {
      nextCycle = today.add(Duration(days: 7 * cfg.interval));
    } else {
      nextCycle = today.add(Duration(days: cfg.interval));
    }
  } else {
    nextCycle = today.add(const Duration(days: 7));
  }

  Future<void> applySnooze(DateTime target, String label) async {
    final previous = t;
    final updated = t.copyWith(
      deadline: target,
      inactiveUntil: t.isRepeating ? target : t.inactiveUntil,
      putOffCount: t.putOffCount + 1,
    );
    await cubit.updateTask(updated);
    AppHaptics.instance.confirm();
    if (!context.mounted) return;
    showUndoToast(
      context,
      message: 'Snoozed "${sanitizeTaskTitle(t.title)}" to $label',
      icon: Icons.snooze,
      onUndo: () => cubit.updateTask(previous),
    );
  }

  final smartPick = TaskRescheduler.suggestBestDate(t, cubit.state.tasks);
  final smartLabel = formatRelativeDueDate(smartPick.targetDate);

  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (sheetCtx) {
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Snooze "${sanitizeTaskTitle(t.title)}"',
                style: Theme.of(
                  sheetCtx,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  ActionChip(
                    avatar: const Icon(Icons.auto_awesome, size: 18),
                    label: Text('Smart: $smartLabel (${smartPick.reason})'),
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      applySnooze(smartPick.targetDate, smartLabel);
                    },
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.wb_sunny_outlined, size: 18),
                    label: const Text('Tomorrow'),
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      applySnooze(tomorrow, 'Tomorrow');
                    },
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.weekend_outlined, size: 18),
                    label: const Text('This Weekend'),
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      applySnooze(thisWeekend, 'This Weekend');
                    },
                  ),
                  ActionChip(
                    avatar: const Icon(Icons.update, size: 18),
                    label: const Text('Next Cycle'),
                    onPressed: () {
                      Navigator.pop(sheetCtx);
                      applySnooze(nextCycle, 'Next Cycle');
                    },
                  ),
                ],
              ),
            ],
          ),
        ),
      );
    },
  );
}
