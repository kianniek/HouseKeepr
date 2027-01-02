import 'package:flutter_test/flutter_test.dart';
import 'package:health_keepr/health_keepr.dart';

void main() {
  group('ChallengeCalendarPlanner', () {
    test('merges overlapping and back-to-back blocks (<= 10 min gap)', () {
      final merged = ChallengeCalendarPlanner.mergeBusyBlocks(const [
        ChallengeBusyBlock(startMinute: 9 * 60, endMinute: 10 * 60 + 30),
        ChallengeBusyBlock(startMinute: 10 * 60 + 40, endMinute: 12 * 60),
        ChallengeBusyBlock(startMinute: 13 * 60, endMinute: 14 * 60),
      ]);
      expect(merged, const [
        ChallengeBusyBlock(startMinute: 9 * 60, endMinute: 12 * 60),
        ChallengeBusyBlock(startMinute: 13 * 60, endMinute: 14 * 60),
      ]);
    });

    test(
      'shifts reminders inside busy block to blockEnd + 5m, skips past 22:00',
      () {
        const blocks = [
          ChallengeBusyBlock(startMinute: 9 * 60, endMinute: 10 * 60 + 30),
          ChallengeBusyBlock(startMinute: 10 * 60 + 35, endMinute: 12 * 60),
          ChallengeBusyBlock(startMinute: 20 * 60, endMinute: 21 * 60 + 58),
        ];
        // Lands inside merged 09:00–12:00 block -> 12:05.
        expect(
          ChallengeCalendarPlanner.shiftReminderMinute(9 * 60 + 30, blocks),
          12 * 60 + 5,
        );
        // Free time stays unchanged.
        expect(
          ChallengeCalendarPlanner.shiftReminderMinute(13 * 60, blocks),
          13 * 60,
        );
        // 21:58 + 5 min = 22:03 > 22:00 -> null (skip/roll to tomorrow).
        expect(
          ChallengeCalendarPlanner.shiftReminderMinute(21 * 60, blocks),
          isNull,
        );
      },
    );

    test('finds top 3 free gaps >= 30 min within 07:00-22:00', () {
      const blocks = [
        ChallengeBusyBlock(startMinute: 7 * 60, endMinute: 9 * 60),
        // 20 min gap (too small, ignored)
        ChallengeBusyBlock(startMinute: 9 * 60 + 20, endMinute: 11 * 60),
        // 60 min gap: 11:00–12:00
        ChallengeBusyBlock(startMinute: 12 * 60, endMinute: 14 * 60),
        // 90 min gap: 14:00–15:30
        ChallengeBusyBlock(startMinute: 15 * 60 + 30, endMinute: 17 * 60),
        // 300 min gap: 17:00–22:00
      ];
      final gaps = ChallengeCalendarPlanner.findFreeGaps(blocks);
      expect(gaps.length, 3);
      expect(gaps[0].formattedRange, '11:00–12:00');
      expect(gaps[1].formattedRange, '14:00–15:30');
      expect(gaps[2].formattedRange, '17:00–22:00');
    });

    test('matches gym event title case-insensitively', () {
      expect(ChallengeCalendarPlanner.eventTitleIndicatesGym('Gym'), isTrue);
      expect(
        ChallengeCalendarPlanner.eventTitleIndicatesGym('Morning gym PPL'),
        isTrue,
      );
      expect(
        ChallengeCalendarPlanner.eventTitleIndicatesGym('Math lecture'),
        isFalse,
      );
      expect(ChallengeCalendarPlanner.eventTitleIndicatesGym(null), isFalse);
    });
  });

  group('Gym day precedence & reminder shift', () {
    test('calendar overrides OpenGym programme which overrides anchorDate', () {
      final run = ChallengeRun(
        id: 'r1',
        title: 'Winter 75',
        startDate: '2027-01-01',
        anchorDate: '2027-01-01',
        dayRhythm: ChallengeDayRhythm.gymOnOddDays, // 2027-01-01 = Gym
        updatedAt: HealthRecordMetadata.nowUtcIso(),
      );
      // 2027-01-01 is Friday (weekday 5); programme says Rest.
      final progWeekdays = {1, 3};
      expect(
        run.isGymDayFor('2027-01-01', activeProgrammeWeekdays: progWeekdays),
        isFalse,
      );
      // Calendar says Gym -> overrides programme.
      expect(
        run.isGymDayFor(
          '2027-01-01',
          calendarHasGymEvent: true,
          activeProgrammeWeekdays: progWeekdays,
        ),
        isTrue,
      );
      // Calendar says Rest -> overrides anchorDate & programme.
      expect(
        run.isGymDayFor(
          '2027-01-01',
          calendarHasGymEvent: false,
          activeProgrammeWeekdays: {1, 3, 5},
        ),
        isFalse,
      );
    });

    test(
      'buildChallengeGoalReminderSlots shifts goal reminders past class block',
      () {
        final run = ChallengeRun(
          id: 'r1',
          title: 'Winter 75',
          startDate: '2027-01-01',
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        );
        final goal = ChallengeGoalDef(
          id: 'g_water',
          runId: 'r1',
          label: 'Water',
          reminderTimes: const ['09:30', '21:00'],
          effectiveFrom: '2027-01-01',
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        );
        final slots = buildChallengeGoalReminderSlots(
          runs: [run],
          goalsByRunId: {
            'r1': [goal],
          },
          resolvedEntriesByRunId: {'r1': const {}},
          todayKey: '2027-01-01',
          todayBusyBlocks: const [
            ChallengeBusyBlock(startMinute: 9 * 60, endMinute: 11 * 60),
            ChallengeBusyBlock(startMinute: 20 * 60, endMinute: 21 * 60 + 58),
          ],
        );
        expect(slots.length, 2);
        // 09:30 shifted to 11:05 and active today.
        expect(slots[0].timeKey, '11:05');
        expect(slots[0].skipToday, isFalse);
        // 21:00 shifted past 22:00 -> skipped today.
        expect(slots[1].timeKey, '21:00');
        expect(slots[1].skipToday, isTrue);
      },
    );
  });

  group('Cache privacy & refresh throttle', () {
    test('ChallengeCalendarDayCache stores strictly minimal keys', () {
      final cache = ChallengeCalendarDayCache(
        dateKey: '2027-01-01',
        busyBlocks: const [
          ChallengeBusyBlock(startMinute: 540, endMinute: 660),
        ],
        hasGymEvent: true,
        updatedAt: '2027-01-01T12:00:00Z',
      );
      final json = cache.toJson();
      expect(json.keys.toSet(), {
        'id',
        'dateKey',
        'busyBlocks',
        'hasGymEvent',
        'updatedAt',
        'isSynced',
      });
    });

    test('ChallengeCalendarSettings throttles silent refresh to 1 hour', () {
      final now = DateTime.utc(2027, 1, 1, 12, 0);
      const settings = ChallengeCalendarSettings(
        enabled: true,
        schoolCalendarId: 'school_cal',
        lastSyncedAt: '2027-01-01T11:30:00Z',
      );
      expect(settings.shouldRefresh(nowUtc: now), isFalse);

      const stale = ChallengeCalendarSettings(
        enabled: true,
        schoolCalendarId: 'school_cal',
        lastSyncedAt: '2027-01-01T10:59:00Z',
      );
      expect(stale.shouldRefresh(nowUtc: now), isTrue);

      const disabled = ChallengeCalendarSettings(
        enabled: false,
        schoolCalendarId: 'school_cal',
      );
      expect(disabled.shouldRefresh(nowUtc: now), isFalse);
    });
  });
}
