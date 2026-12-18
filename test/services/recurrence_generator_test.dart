import 'package:flutter_test/flutter_test.dart';
import 'package:housekeepr/models/task.dart';
import 'package:housekeepr/services/recurrence_generator.dart';

void main() {
  test('generateOccurrencesForTask skips invalid monthly days like Feb 30', () {
    final task = Task(
      id: 'm1',
      title: 'Monthly 30th',
      deadline: DateTime.utc(2026, 1, 30),
      isRepeating: true,
      repeatRule: 'monthly',
      repeatDays: const [30],
    );

    final occ = generateOccurrencesForTask(
      task,
      DateTime.utc(2026, 1, 1),
      DateTime.utc(2026, 3, 31),
    );
    expect(occ, [DateTime.utc(2026, 1, 30), DateTime.utc(2026, 3, 30)]);
  });

  test(
    'generateOccurrencesForTask aligns daily interval phase when windowStart > start',
    () {
      final task = Task(
        id: 'd1',
        title: 'Every 3 days',
        deadline: DateTime.utc(2026, 1, 1),
        isRepeating: true,
        repeatRule: 'every:3:day',
      );

      final occ = generateOccurrencesForTask(
        task,
        DateTime.utc(2026, 1, 2),
        DateTime.utc(2026, 1, 8),
      );
      expect(occ, [DateTime.utc(2026, 1, 4), DateTime.utc(2026, 1, 7)]);
    },
  );
}
