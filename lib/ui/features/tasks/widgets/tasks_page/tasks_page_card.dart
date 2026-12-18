import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../cubits/task_cubit.dart';
import '../../../../../models/task.dart';
import '../../../../../services/app_haptics.dart';
import '../../../../common/app_theme.dart';
import '../../../../common/widgets/task_card.dart';
import '../../../../common/widgets/undo_toast.dart';
import '../../utils/task_date_utils.dart';
import '../task_add_dialog.dart';
import '../task_detail_sheet.dart';
import 'task_snooze_sheet.dart';

class TasksPageCard extends StatelessWidget {
  final Task task;
  final String? householdId;
  final fb.User? currentUser;
  final DateTime? selectedDay;

  const TasksPageCard({
    super.key,
    required this.task,
    this.householdId,
    this.currentUser,
    this.selectedDay,
  });

  @override
  Widget build(BuildContext context) {
    final targetDay = (selectedDay ?? DateTime.now()).toLocal();
    final todayStr = toIsoDateString(targetDay);
    final isCompleted = task.isRepeating
        ? (task.completedDates ?? []).contains(todayStr)
        : task.completed;
    final cubit = context.read<TaskCubit>();
    final displayTitle = sanitizeTaskTitle(task.title);

    Future<void> toggleCompletion() async {
      final nextCompleted = !isCompleted;
      if (nextCompleted) {
        AppHaptics.instance.confirm();
      } else {
        AppHaptics.instance.toggleOff();
      }
      if (task.isRepeating) {
        if (nextCompleted) {
          await cubit.completeOccurrence(task.id, todayStr);
        } else {
          await cubit.uncompleteOccurrence(task.id, todayStr);
        }
      } else {
        await cubit.updateTask(task.copyWith(completed: nextCompleted));
      }

      if (!context.mounted) return;
      showUndoToast(
        context,
        message: nextCompleted
            ? 'Completed "$displayTitle"'
            : 'Reopened "$displayTitle"',
        icon: nextCompleted ? Icons.check_circle_outline : Icons.undo,
        onUndo: () {
          if (task.isRepeating) {
            if (nextCompleted) {
              cubit.uncompleteOccurrence(task.id, todayStr);
            } else {
              cubit.completeOccurrence(task.id, todayStr);
            }
          } else {
            cubit.updateTask(task.copyWith(completed: !nextCompleted));
          }
        },
      );
    }

    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final due = effectiveDueDate(task);
    final overdue = due != null && isOverdue(due) && !isCompleted;
    final dueLabel = due != null ? formatRelativeDueDate(due) : null;
    final freqLabel = task.isRepeating ? repeatFrequencyLabel(task) : null;

    Widget buildSubtitle() {
      final semantic = AppSemanticColors.of(context);
      final amberBg = semantic.warningContainer;
      final amberFg = semantic.onWarningContainer;

      final parts = <Widget>[];
      if (dueLabel != null) {
        if (overdue) {
          parts.add(
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
              decoration: BoxDecoration(
                color: amberBg,
                borderRadius: BorderRadius.circular(6),
              ),
              child: Text(
                dueLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: amberFg,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          );
        } else {
          parts.add(
            Text(
              dueLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          );
        }
      }

      if (freqLabel != null && freqLabel.isNotEmpty) {
        if (parts.isNotEmpty) {
          parts.add(
            Text(
              ' · ',
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          );
        }
        parts.add(
          Flexible(
            child: Text(
              freqLabel,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
            ),
          ),
        );
      }

      if (parts.isEmpty) {
        parts.add(
          Text(
            (task.room != null && task.room!.isNotEmpty)
                ? task.room!
                : 'Whenever',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: scheme.onSurfaceVariant,
            ),
          ),
        );
      }

      return Row(mainAxisSize: MainAxisSize.min, children: parts);
    }

    Widget card = TaskCard(
      task: task,
      icon: getTaskIcon(task),
      isCompleted: isCompleted,
      subtitle: buildSubtitle(),
      onToggleComplete: toggleCompletion,
      onTap: () => showTaskDetailSheet(
        context,
        task,
        householdId: householdId,
        currentUser: currentUser,
      ),
      onSnooze: () => showTaskSnoozeSheet(context, task),
      onLongPress: () => showTaskAddEditDialog(
        context,
        taskToEdit: task,
        currentUser: currentUser,
        householdId: householdId,
      ),
      enableSnooze: !isCompleted,
      isRetrying: task.isRetrying,
      elevation: 0,
      isInactive: false,
    );

    if (isCompleted) {
      card = Opacity(opacity: 0.65, child: card);
    }

    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 200),
      transitionBuilder: (child, anim) {
        final offsetAnim = Tween<Offset>(
          begin: const Offset(0, 0.08),
          end: Offset.zero,
        ).chain(CurveTween(curve: Curves.easeInOut)).animate(anim);
        return SlideTransition(
          position: offsetAnim,
          child: FadeTransition(opacity: anim, child: child),
        );
      },
      child: KeyedSubtree(key: ValueKey(task.id), child: card),
    );
  }
}
