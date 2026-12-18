import 'package:flutter_test/flutter_test.dart';
import 'package:housekeepr/models/task.dart';
import 'package:housekeepr/ui/features/tasks/utils/task_date_utils.dart';

void main() {
  test('formatRelativeDueDate uses calendar days cleanly', () {
    final now = DateTime(2026, 3, 29, 9, 0);
    expect(
      formatRelativeDueDate(DateTime(2026, 3, 30, 8, 0), now: now),
      'Tomorrow',
    );
    expect(
      formatRelativeDueDate(DateTime(2026, 3, 28, 23, 0), now: now),
      '1 day overdue',
    );
  });

  test('effectiveDueDate skips Feb 31 rollover for monthly repeat', () {
    final task = Task(
      id: 'm31',
      title: 'End of month',
      deadline: DateTime.utc(2026, 1, 31),
      isRepeating: true,
      repeatRule: 'monthly',
      repeatDays: const [31],
    );

    final next = effectiveDueDate(task, now: DateTime.utc(2026, 2, 1));
    expect(next, DateTime.utc(2026, 3, 31));
  });
}
