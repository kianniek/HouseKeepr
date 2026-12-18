import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';
import 'package:intl/intl.dart';

import '../../../../../models/task.dart';
import '../../../../../services/task_rescheduler.dart';
import '../../utils/task_date_utils.dart';
import 'tasks_page_card.dart';

class _TaskSectionHeader extends StatelessWidget {
  final String title;
  final int count;
  final bool expanded;
  final VoidCallback onToggle;

  const _TaskSectionHeader({
    required this.title,
    required this.count,
    required this.expanded,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    return InkWell(
      onTap: onToggle,
      borderRadius: BorderRadius.circular(8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
        child: Row(
          children: [
            Icon(
              expanded ? Icons.expand_more : Icons.chevron_right,
              size: 20,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: 6),
            Text(
              title,
              style: theme.textTheme.titleSmall?.copyWith(
                fontWeight: FontWeight.w700,
                color: scheme.onSurface,
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                '$count',
                style: theme.textTheme.labelSmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class TaskListView extends StatelessWidget {
  final List<Task> filtered;
  final String? householdId;
  final fb.User? currentUser;
  final bool dueSoonExpanded;
  final bool upcomingExpanded;
  final bool wheneverExpanded;
  final bool doneExpanded;
  final bool highlightAutoBalance;
  final VoidCallback onToggleDueSoon;
  final VoidCallback onToggleUpcoming;
  final VoidCallback onToggleWhenever;
  final VoidCallback onToggleDone;
  final void Function(Set<String> targetTaskIds) onOpenRebalance;

  const TaskListView({
    super.key,
    required this.filtered,
    required this.householdId,
    required this.currentUser,
    required this.dueSoonExpanded,
    required this.upcomingExpanded,
    required this.wheneverExpanded,
    required this.doneExpanded,
    required this.highlightAutoBalance,
    required this.onToggleDueSoon,
    required this.onToggleUpcoming,
    required this.onToggleWhenever,
    required this.onToggleDone,
    required this.onOpenRebalance,
  });

  bool _isDoneForToday(Task t, String todayStr) {
    if (t.isRepeating) {
      return (t.completedDates ?? []).contains(todayStr);
    }
    return t.completed;
  }

  @override
  Widget build(BuildContext context) {
    final nowUtc = DateTime.now().toUtc();
    final todayStr = nowUtc.toIso8601String().split('T')[0];

    final dueSoonTasks = <Task>[];
    final upcomingTasks = <Task>[];
    final wheneverTasks = <Task>[];
    final doneTasks = <Task>[];

    for (final t in filtered) {
      if (_isDoneForToday(t, todayStr)) {
        doneTasks.add(t);
        continue;
      }
      switch (classifyTimeHorizon(t)) {
        case TimeHorizon.dueSoon:
          dueSoonTasks.add(t);
          break;
        case TimeHorizon.upcoming:
          upcomingTasks.add(t);
          break;
        case TimeHorizon.whenever:
          wheneverTasks.add(t);
          break;
      }
    }

    int compareByEffectiveDue(Task a, Task b) {
      final aDue = effectiveDueDate(a);
      final bDue = effectiveDueDate(b);
      if (aDue == null && bDue == null) return a.title.compareTo(b.title);
      if (aDue == null) return 1;
      if (bDue == null) return -1;
      return aDue.compareTo(bDue);
    }

    dueSoonTasks.sort(compareByEffectiveDue);
    upcomingTasks.sort(compareByEffectiveDue);
    wheneverTasks.sort((a, b) => a.title.compareTo(b.title));

    if (dueSoonTasks.isEmpty &&
        upcomingTasks.isEmpty &&
        wheneverTasks.isEmpty &&
        doneTasks.isEmpty) {
      return const Center(child: Text('No tasks found'));
    }

    final listChildren = <Widget>[];

    final overdueTasks = dueSoonTasks.where((t) {
      final due = effectiveDueDate(t);
      return due != null && isOverdue(due);
    }).toList();

    if (overdueTasks.length >= 3) {
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      listChildren.add(
        Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
          child: AnimatedContainer(
            duration: const Duration(milliseconds: 300),
            decoration: BoxDecoration(
              color: highlightAutoBalance
                  ? scheme.primaryContainer
                  : scheme.secondaryContainer.withValues(alpha: 0.65),
              borderRadius: BorderRadius.circular(14),
              border: highlightAutoBalance
                  ? Border.all(color: scheme.primary, width: 2)
                  : null,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Row(
                children: [
                  Icon(
                    Icons.auto_awesome,
                    size: 20,
                    color: scheme.onSecondaryContainer,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      '${overdueTasks.length} tasks piled up. Spread them across this week?',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: scheme.onSecondaryContainer,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton.tonal(
                    onPressed: () {
                      final eligibleIds =
                          TaskRescheduler.getEligibleRebalanceTasks(
                            filtered,
                          ).map((t) => t.id).toSet();
                      onOpenRebalance(eligibleIds);
                    },
                    style: FilledButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 6,
                      ),
                    ),
                    child: const Text('Auto-Balance'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }

    void addSection({
      required String title,
      required List<Task> items,
      required bool expanded,
      required VoidCallback onToggle,
    }) {
      if (items.isEmpty) return;
      listChildren.add(
        _TaskSectionHeader(
          title: title,
          count: items.length,
          expanded: expanded,
          onToggle: onToggle,
        ),
      );
      if (expanded) {
        listChildren.addAll(
          items.map(
            (t) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TasksPageCard(
                task: t,
                householdId: householdId,
                currentUser: currentUser,
              ),
            ),
          ),
        );
      }
    }

    addSection(
      title: 'Due Soon',
      items: dueSoonTasks,
      expanded: dueSoonExpanded,
      onToggle: onToggleDueSoon,
    );
    addSection(
      title: 'Upcoming',
      items: upcomingTasks,
      expanded: upcomingExpanded,
      onToggle: onToggleUpcoming,
    );
    addSection(
      title: 'Whenever',
      items: wheneverTasks,
      expanded: wheneverExpanded,
      onToggle: onToggleWhenever,
    );
    addSection(
      title: 'Done',
      items: doneTasks,
      expanded: doneExpanded,
      onToggle: onToggleDone,
    );

    return ListView(
      padding: EdgeInsets.only(
        bottom: 88 + MediaQuery.paddingOf(context).bottom,
      ),
      children: listChildren,
    );
  }
}

class DayFilteredTaskListView extends StatelessWidget {
  final List<Task> filtered;
  final DateTime selectedDay;
  final String? householdId;
  final fb.User? currentUser;
  final bool overdueExpanded;
  final bool dayScheduledExpanded;
  final bool doneExpanded;
  final VoidCallback onToggleOverdue;
  final VoidCallback onToggleDayScheduled;
  final VoidCallback onToggleDone;
  final VoidCallback onShowAllTasks;

  const DayFilteredTaskListView({
    super.key,
    required this.filtered,
    required this.selectedDay,
    required this.householdId,
    required this.currentUser,
    required this.overdueExpanded,
    required this.dayScheduledExpanded,
    required this.doneExpanded,
    required this.onToggleOverdue,
    required this.onToggleDayScheduled,
    required this.onToggleDone,
    required this.onShowAllTasks,
  });

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final targetDay = DateTime(
      selectedDay.year,
      selectedDay.month,
      selectedDay.day,
    );
    final isToday = targetDay == today;

    final overdueTasks = <Task>[];
    final scheduledTasks = <Task>[];
    final doneTasks = <Task>[];

    for (final t in filtered) {
      final completedOnDay = isTaskCompletedOnDate(t, targetDay);
      if (doesTaskOccurOnDate(t, targetDay, now: now)) {
        if (completedOnDay) {
          doneTasks.add(t);
        } else {
          scheduledTasks.add(t);
        }
        continue;
      }

      if (isToday && !completedOnDay) {
        final due = effectiveDueDate(t, now: now);
        if (due != null && isOverdue(due, now: now)) {
          overdueTasks.add(t);
        }
      }
    }

    overdueTasks.sort((a, b) => b.priority.index.compareTo(a.priority.index));
    scheduledTasks.sort((a, b) => b.priority.index.compareTo(a.priority.index));

    if (overdueTasks.isEmpty && scheduledTasks.isEmpty && doneTasks.isEmpty) {
      final theme = Theme.of(context);
      final scheme = theme.colorScheme;
      final dateLabel = isToday
          ? 'Today'
          : DateFormat('EEE, MMM d').format(targetDay);
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.event_available_outlined,
                size: 36,
                color: scheme.outline,
              ),
              const SizedBox(height: 8),
              Text(
                'No tasks scheduled for $dateLabel',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              TextButton(
                onPressed: onShowAllTasks,
                child: const Text('Show all tasks'),
              ),
            ],
          ),
        ),
      );
    }

    final listChildren = <Widget>[];

    void addDaySection({
      required String title,
      required List<Task> items,
      required bool expanded,
      required VoidCallback onToggle,
    }) {
      if (items.isEmpty) return;
      listChildren.add(
        _TaskSectionHeader(
          title: title,
          count: items.length,
          expanded: expanded,
          onToggle: onToggle,
        ),
      );
      if (expanded) {
        listChildren.addAll(
          items.map(
            (t) => Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: TasksPageCard(
                task: t,
                householdId: householdId,
                currentUser: currentUser,
                selectedDay: targetDay,
              ),
            ),
          ),
        );
      }
    }

    if (isToday) {
      addDaySection(
        title: 'Overdue',
        items: overdueTasks,
        expanded: overdueExpanded,
        onToggle: onToggleOverdue,
      );
    }

    addDaySection(
      title: isToday
          ? 'Due Today'
          : 'Due ${DateFormat('EEE, MMM d').format(targetDay)}',
      items: scheduledTasks,
      expanded: dayScheduledExpanded,
      onToggle: onToggleDayScheduled,
    );

    addDaySection(
      title: 'Done',
      items: doneTasks,
      expanded: doneExpanded,
      onToggle: onToggleDone,
    );

    return ListView(
      padding: EdgeInsets.only(
        bottom: 88 + MediaQuery.paddingOf(context).bottom,
      ),
      children: listChildren,
    );
  }
}
