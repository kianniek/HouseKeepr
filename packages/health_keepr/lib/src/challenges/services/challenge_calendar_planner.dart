import '../models/challenge_calendar_cache.dart';

/// Pure helpers for merging school agenda blocks, shifting reminders outside
/// classes, detecting "gym" event titles, and finding free windows.
class ChallengeCalendarPlanner {
  const ChallengeCalendarPlanner._();

  static const int defaultMergeGapMinutes = 10;
  static const int defaultShiftBufferMinutes = 5;
  static const int defaultWakingStartMinute = 7 * 60; // 07:00
  static const int defaultWakingEndMinute = 22 * 60; // 22:00
  static const int defaultMinFreeGapMinutes = 30;

  /// Case-insensitive check for `"gym"` anywhere in an event title.
  static bool eventTitleIndicatesGym(String? title) {
    if (title == null) return false;
    return title.toLowerCase().contains('gym');
  }

  /// Sorts and merges overlapping or back-to-back busy blocks whose gap is
  /// `<= maxGapMinutes`.
  static List<ChallengeBusyBlock> mergeBusyBlocks(
    List<ChallengeBusyBlock> blocks, {
    int maxGapMinutes = defaultMergeGapMinutes,
  }) {
    if (blocks.isEmpty) return const <ChallengeBusyBlock>[];
    final sorted = blocks.where((b) => b.endMinute > b.startMinute).toList()
      ..sort((a, b) {
        final cmp = a.startMinute.compareTo(b.startMinute);
        return cmp != 0 ? cmp : a.endMinute.compareTo(b.endMinute);
      });
    if (sorted.isEmpty) return const <ChallengeBusyBlock>[];

    final merged = <ChallengeBusyBlock>[sorted.first];
    for (var i = 1; i < sorted.length; i++) {
      final prev = merged.last;
      final cur = sorted[i];
      if (cur.startMinute <= prev.endMinute + maxGapMinutes) {
        merged[merged.length - 1] = ChallengeBusyBlock(
          startMinute: prev.startMinute,
          endMinute: cur.endMinute > prev.endMinute
              ? cur.endMinute
              : prev.endMinute,
        );
      } else {
        merged.add(cur);
      }
    }
    return merged;
  }

  /// Shifts [minute] to `blockEnd + bufferMinutes` if it lands inside a merged
  /// busy block. Returns `null` if the shifted time exceeds [latestMinute].
  static int? shiftReminderMinute(
    int minute,
    List<ChallengeBusyBlock> busyBlocks, {
    int bufferMinutes = defaultShiftBufferMinutes,
    int maxGapMinutes = defaultMergeGapMinutes,
    int latestMinute = defaultWakingEndMinute,
  }) {
    final merged = mergeBusyBlocks(busyBlocks, maxGapMinutes: maxGapMinutes);
    var candidate = minute;
    for (final block in merged) {
      if (candidate >= block.startMinute && candidate <= block.endMinute) {
        candidate = block.endMinute + bufferMinutes;
        if (candidate > latestMinute) return null;
      }
    }
    return candidate;
  }

  /// Finds up to [limit] free gaps of at least [minGapMinutes] within
  /// `[dayStartMinute, dayEndMinute]` after subtracting [busyBlocks].
  static List<ChallengeFreeGap> findFreeGaps(
    List<ChallengeBusyBlock> busyBlocks, {
    int dayStartMinute = defaultWakingStartMinute,
    int dayEndMinute = defaultWakingEndMinute,
    int minGapMinutes = defaultMinFreeGapMinutes,
    int maxGapMinutes = defaultMergeGapMinutes,
    int limit = 3,
  }) {
    final merged = mergeBusyBlocks(busyBlocks, maxGapMinutes: maxGapMinutes);
    final gaps = <ChallengeFreeGap>[];
    var cursor = dayStartMinute;

    for (final block in merged) {
      if (block.endMinute <= cursor) continue;
      if (block.startMinute >= dayEndMinute) break;
      final gapEnd = block.startMinute < dayEndMinute
          ? block.startMinute
          : dayEndMinute;
      if (gapEnd - cursor >= minGapMinutes) {
        gaps.add(ChallengeFreeGap(startMinute: cursor, endMinute: gapEnd));
        if (gaps.length >= limit) return gaps;
      }
      if (block.endMinute > cursor) {
        cursor = block.endMinute;
      }
    }

    if (dayEndMinute - cursor >= minGapMinutes && gaps.length < limit) {
      gaps.add(ChallengeFreeGap(startMinute: cursor, endMinute: dayEndMinute));
    }
    return gaps;
  }
}
