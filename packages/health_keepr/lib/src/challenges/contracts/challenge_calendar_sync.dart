import '../../contracts/health_data_store.dart';
import '../models/challenge_calendar_cache.dart';

/// Lightweight calendar descriptor exposed to `packages/health_keepr` without
/// importing `googleapis`.
class ChallengeCalendarOption {
  const ChallengeCalendarOption({
    required this.id,
    required this.summary,
    this.isPrimary = false,
  });

  final String id;
  final String summary;
  final bool isPrimary;
}

/// Host-bridged, opt-in, read-only Google Calendar adapter.
///
/// Implementations cache only minimal per-day snapshots (`busyBlocks` and
/// `hasGymEvent`) inside [HealthDataStore] so `packages/health_keepr` remains
/// 100% offline-capable.
abstract class ChallengeCalendarSyncAdapter {
  /// Returns available Google Calendars for the signed-in user.
  Future<List<ChallengeCalendarOption>> listCalendars();

  /// Refreshes the rolling 7-day local cache in [store] using [settings].
  ///
  /// When [force] is `false`, implementations skip network calls if
  /// `settings.shouldRefresh(...)` is `false`.
  /// Returns the updated [ChallengeCalendarSettings] (with new `lastSyncedAt`
  /// when a sync ran), or `null` when skipped or unavailable.
  Future<ChallengeCalendarSettings?> syncRollingWindow(
    HealthDataStore store,
    ChallengeCalendarSettings settings, {
    bool force = false,
  });
}
