import 'package:flutter_test/flutter_test.dart';
import 'package:housekeepr/services/notification_service.dart';

void main() {
  test('buildChallengeReminderSignature changes on every scheduling input', () {
    final base = NotificationService.buildChallengeReminderSignature(
      enabled: true,
      hour: 21,
      minute: 0,
      allActiveCompletedToday: false,
      activeRunCount: 1,
    );

    expect(
      NotificationService.buildChallengeReminderSignature(
        enabled: false,
        hour: 21,
        minute: 0,
        allActiveCompletedToday: false,
        activeRunCount: 1,
      ),
      isNot(base),
    );
    expect(
      NotificationService.buildChallengeReminderSignature(
        enabled: true,
        hour: 20,
        minute: 0,
        allActiveCompletedToday: false,
        activeRunCount: 1,
      ),
      isNot(base),
    );
    expect(
      NotificationService.buildChallengeReminderSignature(
        enabled: true,
        hour: 21,
        minute: 30,
        allActiveCompletedToday: false,
        activeRunCount: 1,
      ),
      isNot(base),
    );
    expect(
      NotificationService.buildChallengeReminderSignature(
        enabled: true,
        hour: 21,
        minute: 0,
        allActiveCompletedToday: true,
        activeRunCount: 1,
      ),
      isNot(base),
    );
    expect(
      NotificationService.buildChallengeReminderSignature(
        enabled: true,
        hour: 21,
        minute: 0,
        allActiveCompletedToday: false,
        activeRunCount: 2,
      ),
      isNot(base),
    );
  });

  test('buildChallengeGoalRemindersSignature changes on slot inputs', () {
    final base = NotificationService.buildChallengeGoalRemindersSignature([
      (
        hour: 9,
        minute: 0,
        skipToday: false,
        displayLabels: ['Walk'],
        booleanTargets: [(runId: 'r1', goalId: 'g1')],
      ),
    ]);

    expect(
      NotificationService.buildChallengeGoalRemindersSignature([
        (
          hour: 10,
          minute: 0,
          skipToday: false,
          displayLabels: ['Walk'],
          booleanTargets: [(runId: 'r1', goalId: 'g1')],
        ),
      ]),
      isNot(base),
    );
    expect(
      NotificationService.buildChallengeGoalRemindersSignature([
        (
          hour: 9,
          minute: 0,
          skipToday: true,
          displayLabels: ['Walk'],
          booleanTargets: [(runId: 'r1', goalId: 'g1')],
        ),
      ]),
      isNot(base),
    );
    expect(
      NotificationService.buildChallengeGoalRemindersSignature([
        (
          hour: 9,
          minute: 0,
          skipToday: false,
          displayLabels: ['Walk', 'Read'],
          booleanTargets: [(runId: 'r1', goalId: 'g1')],
        ),
      ]),
      isNot(base),
    );
  });
}
