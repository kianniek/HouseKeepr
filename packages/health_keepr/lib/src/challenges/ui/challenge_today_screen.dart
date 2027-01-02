import 'dart:async';

import 'package:flutter/material.dart';

import '../../contracts/health_data_store.dart';
import '../../contracts/health_record_metadata.dart';
import '../contracts/challenge_calendar_sync.dart';
import '../contracts/challenge_reminder_scheduler.dart';
import '../models/challenge_calendar_cache.dart';
import '../models/challenge_daily_log.dart';
import '../models/challenge_goal_def.dart';
import '../models/challenge_goal_reminder_slot.dart';
import '../models/challenge_reminder_settings.dart';
import '../models/challenge_run.dart';
import '../models/challenge_template.dart';
import '../services/challenge_autofill_reader.dart';
import '../services/challenge_calendar_planner.dart';
import '../services/challenge_evaluator.dart';
import '../storage/challenge_repository.dart';
import 'add_goal_sheet.dart';
import 'challenge_builder_screen.dart';

/// Phase 1 Today screen for managing concurrent/repeatable 75-day custom
/// challenges with ledger-only completion (`X/75`), read-only auto-fill from
/// `food_tracker` and `open_gym`, manual overrides, and 1 global daily reminder.
class ChallengeTodayScreen extends StatefulWidget {
  const ChallengeTodayScreen({
    super.key,
    required this.store,
    this.reminderScheduler,
    this.calendarSync,
    this.evaluator = const ChallengeEvaluator(),
    this.clock,
  });

  final HealthDataStore store;
  final ChallengeReminderScheduler? reminderScheduler;
  final ChallengeCalendarSyncAdapter? calendarSync;
  final ChallengeEvaluator evaluator;

  /// Optional clock override for deterministic tests.
  final DateTime Function()? clock;

  @override
  State<ChallengeTodayScreen> createState() => _ChallengeTodayScreenState();
}

class _ChallengeTodayScreenState extends State<ChallengeTodayScreen> {
  late final ChallengeRepository _repo = ChallengeRepository(widget.store);
  late final ChallengeAutofillReader _autofill = ChallengeAutofillReader(
    widget.store,
  );

  bool _loading = true;
  List<ChallengeTemplate> _templates = const <ChallengeTemplate>[];
  List<ChallengeRun> _runs = const <ChallengeRun>[];
  ChallengeRun? _selectedRun;
  List<ChallengeGoalDef> _runGoals = const <ChallengeGoalDef>[];
  ChallengeDailyLog? _todayLog;
  Map<String, ChallengeGoalEntry> _resolvedEntries =
      const <String, ChallengeGoalEntry>{};
  ChallengeDayEvaluation? _todayEval;
  ChallengeLedgerSummary? _ledger;
  Set<int>? _activeProgrammeWeekdays;
  ChallengeCalendarSettings _calendarSettings =
      const ChallengeCalendarSettings();
  ChallengeCalendarDayCache? _todayCalendarCache;
  ChallengeReminderSettings _reminderSettings =
      const ChallengeReminderSettings();
  bool _freeGapsExpanded = false;

  bool? get _calendarHasGymEvent =>
      _calendarSettings.enabled && _todayCalendarCache != null
      ? _todayCalendarCache!.hasGymEvent
      : null;

  List<ChallengeBusyBlock> get _todayBusyBlocks =>
      _calendarSettings.enabled && _todayCalendarCache != null
      ? _todayCalendarCache!.busyBlocks
      : const <ChallengeBusyBlock>[];

  String get _todayKey =>
      formatChallengeDateKey((widget.clock ?? DateTime.now)());

  @override
  void initState() {
    super.initState();
    unawaited(_loadAll());
  }

  Future<void> _loadAll({String? preferRunId}) async {
    final templates = await _repo.loadTemplates();
    final runs = await _repo.loadRuns();
    final reminderSettings = await _repo.loadReminderSettings();
    var calendarSettings = await _repo.loadCalendarSettings();
    var todayCalCache = await _repo.loadCalendarDayCache(_todayKey);

    final calAdapter = widget.calendarSync;
    if (calAdapter != null &&
        calendarSettings.shouldRefresh(
          nowUtc: (widget.clock ?? DateTime.now)().toUtc(),
        )) {
      try {
        final updatedSettings = await calAdapter.syncRollingWindow(
          widget.store,
          calendarSettings,
          force: false,
        );
        if (updatedSettings != null) {
          calendarSettings = updatedSettings;
          await _repo.saveCalendarSettings(calendarSettings);
          todayCalCache = await _repo.loadCalendarDayCache(_todayKey);
        }
      } catch (_) {
        // Offline or signed out — fall back to last local cache silently.
      }
    }

    ChallengeRun? selected;
    if (preferRunId != null) {
      selected = runs.cast<ChallengeRun?>().firstWhere(
        (r) => r?.id == preferRunId,
        orElse: () => null,
      );
    }
    selected ??= _selectedRun != null
        ? runs.cast<ChallengeRun?>().firstWhere(
            (r) => r?.id == _selectedRun!.id,
            orElse: () => null,
          )
        : null;
    selected ??= runs.isNotEmpty ? runs.first : null;

    if (!mounted) return;
    _templates = templates;
    _runs = runs;
    _selectedRun = selected;
    _reminderSettings = reminderSettings;
    _calendarSettings = calendarSettings;
    _todayCalendarCache = todayCalCache;

    if (selected != null) {
      await _loadRunState(selected);
    } else {
      setState(() {
        _runGoals = const <ChallengeGoalDef>[];
        _todayLog = null;
        _resolvedEntries = const <String, ChallengeGoalEntry>{};
        _todayEval = null;
        _ledger = null;
        _loading = false;
      });
    }
  }

  Future<void> _loadRunState(ChallengeRun run) async {
    final todayKey = _todayKey;
    final goals = await _repo.loadGoalDefs(run.id);
    final rawLogs = await _repo.loadDailyLogsForRun(run.id);
    final programmeWeekdays = await _autofill.readActiveProgrammeWeekdays();

    // Materialize and freeze any unfrozen past day logs on first open after
    // midnight rollover so later food_tracker / open_gym / goal_defs edits
    // cannot retroactively alter historical completion.
    final logs = <ChallengeDailyLog>[];
    for (final log in rawLogs) {
      if (!log.isFrozen && log.dateKey.compareTo(todayKey) < 0) {
        final pastGoals = widget.evaluator.activeGoalsForDate(
          run: run,
          allGoals: goals,
          dateKey: log.dateKey,
          activeProgrammeWeekdays: programmeWeekdays,
        );
        final snapshottedEntries = <String, ChallengeGoalEntry>{
          for (final g in pastGoals)
            g.id: (log.entries[g.id] ?? const ChallengeGoalEntry()).copyWith(
              targetSnapshot: ChallengeGoalTargetSnapshot.fromGoal(g),
            ),
        };
        final pastEval = widget.evaluator.evaluateDay(
          run: run,
          allGoals: goals,
          dateKey: log.dateKey,
          resolvedEntries: snapshottedEntries,
          activeProgrammeWeekdays: programmeWeekdays,
        );
        final frozenPast = log.copyWith(
          entries: snapshottedEntries,
          isFrozen: true,
          evaluatedComplete: pastEval.isComplete,
        );
        await _repo.saveDailyLog(frozenPast);
        logs.add(frozenPast);
      } else {
        logs.add(log);
      }
    }

    final todayLog = logs.cast<ChallengeDailyLog?>().firstWhere(
      (l) => l?.dateKey == todayKey,
      orElse: () => null,
    );
    final activeTodayGoals = widget.evaluator.activeGoalsForDate(
      run: run,
      allGoals: goals,
      dateKey: todayKey,
      calendarHasGymEvent: _calendarHasGymEvent,
      activeProgrammeWeekdays: programmeWeekdays,
    );
    final snapshot = await _autofill.readSnapshotForDate(todayKey);
    final effectiveGoals = _autofill.applyLiveTargets(
      goals: goals,
      snapshot: snapshot,
      isFrozen: todayLog?.isFrozen == true,
    );
    final resolved = _autofill.mergeEntries(
      goals: activeTodayGoals,
      existingLog: todayLog,
      snapshot: snapshot,
      todayKey: todayKey,
    );
    final eval = widget.evaluator.evaluateDay(
      run: run,
      allGoals: effectiveGoals,
      dateKey: todayKey,
      resolvedEntries: resolved,
      calendarHasGymEvent: _calendarHasGymEvent,
      activeProgrammeWeekdays: programmeWeekdays,
    );
    final mergedLogsForLedger = <ChallengeDailyLog>[
      for (final log in logs)
        if (log.dateKey != todayKey) log,
      ChallengeDailyLog(
        id: ChallengeDailyLog.recordIdFor(run.id, todayKey),
        runId: run.id,
        dateKey: todayKey,
        entries: resolved,
        oneLineLog: todayLog?.oneLineLog ?? '',
        isFrozen: todayLog?.isFrozen ?? false,
        evaluatedComplete: todayLog?.isFrozen == true
            ? todayLog!.evaluatedComplete
            : eval.isComplete,
        updatedAt: todayLog?.updatedAt ?? HealthRecordMetadata.nowUtcIso(),
      ),
    ];
    final ledger = widget.evaluator.evaluateLedger(
      run: run,
      allGoals: goals,
      logs: mergedLogsForLedger,
      activeProgrammeWeekdays: programmeWeekdays,
    );

    if (!mounted) return;
    setState(() {
      _selectedRun = run;
      _runGoals = goals;
      _todayLog = todayLog;
      _resolvedEntries = resolved;
      _todayEval = eval;
      _ledger = ledger;
      _activeProgrammeWeekdays = programmeWeekdays;
      _loading = false;
    });
  }

  Future<void> _syncReminderNotification() async {
    final scheduler = widget.reminderScheduler;
    if (scheduler == null) return;
    final activeRuns = _runs
        .where((r) => r.status == ChallengeRunStatus.active)
        .toList();
    final todayKey = _todayKey;
    final goalsByRunId = <String, List<ChallengeGoalDef>>{};
    final resolvedByRunId = <String, Map<String, ChallengeGoalEntry>>{};
    var allCompletedToday = activeRuns.isNotEmpty;

    for (final run in activeRuns) {
      if (_selectedRun?.id == run.id) {
        goalsByRunId[run.id] = _runGoals;
        resolvedByRunId[run.id] = _resolvedEntries;
        if (!(_todayEval?.isComplete ?? false)) {
          allCompletedToday = false;
        }
      } else {
        final goals = await _repo.loadGoalDefs(run.id);
        final log = await _repo.loadDailyLog(run.id, todayKey);
        final activeGoals = widget.evaluator.activeGoalsForDate(
          run: run,
          allGoals: goals,
          dateKey: todayKey,
          activeProgrammeWeekdays: _activeProgrammeWeekdays,
        );
        final snapshot = await _autofill.readSnapshotForDate(todayKey);
        final resolved = _autofill.mergeEntries(
          goals: activeGoals,
          existingLog: log,
          snapshot: snapshot,
          todayKey: todayKey,
        );
        goalsByRunId[run.id] = goals;
        resolvedByRunId[run.id] = resolved;
        final eval = widget.evaluator.evaluateDay(
          run: run,
          allGoals: goals,
          dateKey: todayKey,
          resolvedEntries: resolved,
          activeProgrammeWeekdays: _activeProgrammeWeekdays,
        );
        if (!eval.isComplete) {
          allCompletedToday = false;
        }
      }
    }

    await scheduler.syncChallengeReminder(
      settings: _reminderSettings,
      allActiveCompletedToday: allCompletedToday,
      activeRunCount: activeRuns.length,
    );

    final slots = buildChallengeGoalReminderSlots(
      runs: activeRuns,
      goalsByRunId: goalsByRunId,
      resolvedEntriesByRunId: resolvedByRunId,
      todayKey: todayKey,
      calendarHasGymEvent: _calendarHasGymEvent,
      todayBusyBlocks: _todayBusyBlocks,
      activeProgrammeWeekdays: _activeProgrammeWeekdays,
      evaluator: widget.evaluator,
    );
    await scheduler.syncChallengeGoalReminders(slots);
  }

  Future<void> _persistEntryUpdate(
    ChallengeGoalDef goal,
    ChallengeGoalEntry updatedEntry, {
    String? oneLineLog,
  }) async {
    final run = _selectedRun;
    if (run == null) return;
    final todayKey = _todayKey;
    final nextEntries = Map<String, ChallengeGoalEntry>.from(_resolvedEntries)
      ..[goal.id] = updatedEntry;
    final nextNote = oneLineLog ?? _todayLog?.oneLineLog ?? '';
    final eval = widget.evaluator.evaluateDay(
      run: run,
      allGoals: _runGoals,
      dateKey: todayKey,
      resolvedEntries: nextEntries,
      activeProgrammeWeekdays: _activeProgrammeWeekdays,
    );
    final log = ChallengeDailyLog(
      id: ChallengeDailyLog.recordIdFor(run.id, todayKey),
      runId: run.id,
      dateKey: todayKey,
      entries: nextEntries,
      oneLineLog: nextNote,
      isFrozen: _todayLog?.isFrozen ?? false,
      evaluatedComplete: eval.isComplete,
      updatedAt: HealthRecordMetadata.nowUtcIso(),
    );
    await _repo.saveDailyLog(log);
    await _loadRunState(run);
    await _syncReminderNotification();
  }

  Future<void> _freezeTodayCheckIn() async {
    final run = _selectedRun;
    if (run == null) return;
    final todayKey = _todayKey;
    final activeTodayGoals = widget.evaluator.activeGoalsForDate(
      run: run,
      allGoals: _runGoals,
      dateKey: todayKey,
      calendarHasGymEvent: _calendarHasGymEvent,
      activeProgrammeWeekdays: _activeProgrammeWeekdays,
    );
    final liveGoalsById = <String, ChallengeGoalDef>{
      for (final item in _todayEval?.goals ?? const <ChallengeGoalEvaluation>[])
        item.goal.id: item.goal,
    };
    final snapshottedEntries = <String, ChallengeGoalEntry>{
      for (final g in activeTodayGoals)
        g.id: (_resolvedEntries[g.id] ?? const ChallengeGoalEntry()).copyWith(
          targetSnapshot: ChallengeGoalTargetSnapshot.fromGoal(
            liveGoalsById[g.id] ?? g,
          ),
        ),
    };
    final eval = widget.evaluator.evaluateDay(
      run: run,
      allGoals: _runGoals,
      dateKey: todayKey,
      resolvedEntries: snapshottedEntries,
      activeProgrammeWeekdays: _activeProgrammeWeekdays,
    );
    final frozen = ChallengeDailyLog(
      id: ChallengeDailyLog.recordIdFor(run.id, todayKey),
      runId: run.id,
      dateKey: todayKey,
      entries: snapshottedEntries,
      oneLineLog: _todayLog?.oneLineLog ?? '',
      isFrozen: true,
      evaluatedComplete: eval.isComplete,
      updatedAt: HealthRecordMetadata.nowUtcIso(),
    );
    await _repo.saveDailyLog(frozen);
    await _loadRunState(run);
    await _syncReminderNotification();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          eval.isComplete
              ? 'Day checked in & frozen (${_ledger?.completedDays}/${run.durationDays}).'
              : 'Today\'s snapshot saved & frozen.',
        ),
      ),
    );
  }

  Future<void> _startNewRunDialog() async {
    final template = _templates.isNotEmpty
        ? _templates.first
        : ChallengeTemplate.default75Day();
    final titleController = TextEditingController(text: template.title);
    var rhythm = ChallengeDayRhythm.gymOnOddDays;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (ctx, setDialogState) => AlertDialog(
          title: const Text('Start New 75-Day Run'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              TextField(
                controller: titleController,
                decoration: const InputDecoration(
                  labelText: 'Run name',
                  border: OutlineInputBorder(),
                ),
                textCapitalization: TextCapitalization.sentences,
              ),
              const SizedBox(height: 12),
              DropdownButtonFormField<ChallengeDayRhythm>(
                initialValue: rhythm,
                isExpanded: true,
                decoration: const InputDecoration(
                  labelText: 'Alternating cadence',
                  border: OutlineInputBorder(),
                ),
                items: const <DropdownMenuItem<ChallengeDayRhythm>>[
                  DropdownMenuItem(
                    value: ChallengeDayRhythm.gymOnOddDays,
                    child: Text('Day 1 is Gym Day'),
                  ),
                  DropdownMenuItem(
                    value: ChallengeDayRhythm.gymOnEvenDays,
                    child: Text('Day 1 is Active Rest Day'),
                  ),
                ],
                onChanged: (value) {
                  if (value != null) {
                    setDialogState(() => rhythm = value);
                  }
                },
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(false),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogCtx).pop(true),
              child: const Text('Start'),
            ),
          ],
        ),
      ),
    );
    if (confirmed != true) return;
    final created = await _repo.createRunFromTemplate(
      template,
      title: titleController.text.trim(),
      startDate: _todayKey,
      dayRhythm: rhythm,
    );
    await _loadAll(preferRunId: created.id);
    await _syncReminderNotification();
  }

  Future<void> _confirmDeleteRun(ChallengeRun run) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text('Delete "${run.title}"?'),
        content: const Text(
          'This removes this run and all of its goals and daily logs from '
          'this device. Templates, custom blocks, and other runs are kept.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(dialogCtx).colorScheme.error,
              foregroundColor: Theme.of(dialogCtx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(dialogCtx).pop(true),
            child: const Text('Delete'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;
    await _repo.deleteRun(run.id);
    _selectedRun = null;
    await _loadAll();
    await _syncReminderNotification();
    if (!mounted) return;
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text('Deleted "${run.title}".')));
  }

  Future<void> _openBuilder({ChallengeRun? editRun}) async {
    final savedId = await Navigator.of(context).push<String>(
      MaterialPageRoute<String>(
        builder: (_) => ChallengeBuilderScreen(
          store: widget.store,
          activeRun: editRun,
          template: editRun == null ? null : null,
          clock: widget.clock,
        ),
      ),
    );
    if (savedId == null || !mounted) return;
    await _loadAll(preferRunId: savedId);
    await _syncReminderNotification();
  }

  Future<void> _addGoal() async {
    final run = _selectedRun;
    if (run == null) return;
    final goal = await AddGoalSheet.show(
      context,
      runId: run.id,
      effectiveDateKey: _todayKey,
      nextSortOrder: _runGoals.length,
    );
    if (goal == null) return;
    await _repo.saveGoalDef(goal);
    await _loadRunState(run);
    await _syncReminderNotification();
  }

  Future<void> _archiveGoal(ChallengeGoalDef goal) async {
    final run = _selectedRun;
    if (run == null) return;
    await _repo.archiveGoal(goal, archivedFromDateKey: _todayKey);
    await _loadRunState(run);
    await _syncReminderNotification();
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text('Archived "${goal.label}" from $_todayKey onward.'),
      ),
    );
  }

  Future<void> _editGoalReminderTimes(ChallengeGoalDef goal) async {
    final run = _selectedRun;
    if (run == null) return;
    var draft = List<String>.from(goal.reminderTimes);
    final saved = await showModalBottomSheet<List<String>>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) => SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  'Reminders: ${goal.label}',
                  style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  'Multiple times allowed. Goals at the same time group into one notification. '
                  'Skipped automatically once met today.',
                  style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                    color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 12),
                if (draft.isEmpty)
                  Text(
                    'No reminder times set.',
                    style: Theme.of(ctx).textTheme.bodyMedium?.copyWith(
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  )
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: draft
                        .map(
                          (t) => InputChip(
                            avatar: const Icon(Icons.alarm, size: 16),
                            label: Text(t),
                            onDeleted: () => setSheetState(() {
                              draft = draft.where((x) => x != t).toList();
                            }),
                          ),
                        )
                        .toList(),
                  ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showTimePicker(
                      context: ctx,
                      initialTime: const TimeOfDay(hour: 9, minute: 0),
                    );
                    if (picked == null) return;
                    final key =
                        '${picked.hour.toString().padLeft(2, '0')}:${picked.minute.toString().padLeft(2, '0')}';
                    setSheetState(() {
                      draft = normalizeChallengeReminderTimes(<String>[
                        ...draft,
                        key,
                      ]);
                    });
                  },
                  icon: const Icon(Icons.alarm_add),
                  label: const Text('Add time'),
                ),
                const SizedBox(height: 12),
                FilledButton(
                  onPressed: () => Navigator.of(sheetCtx).pop(draft),
                  child: const Text('Save'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    if (saved == null) return;
    await _repo.updateGoalReminderTimes(goal, saved);
    await _loadRunState(run);
    await _syncReminderNotification();
  }

  Future<void> _editNumericGoal(
    ChallengeGoalDef goal,
    ChallengeGoalEntry current,
  ) async {
    final controller = TextEditingController(
      text: current.numericValue != null
          ? _formatNumber(current.numericValue!)
          : '',
    );
    final result = await showDialog<double>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(goal.label),
        content: TextField(
          controller: controller,
          autofocus: true,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          decoration: InputDecoration(
            labelText: goal.unit != null ? 'Value (${goal.unit})' : 'Value',
            helperText: goal.targetValue != null
                ? '${goal.isUpperBound ? "Max" : "Target"}: ${_formatNumber(goal.targetValue!)} ${goal.unit ?? ""}'
                : null,
            border: const OutlineInputBorder(),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = double.tryParse(controller.text.trim());
              if (parsed != null) Navigator.of(dialogCtx).pop(parsed);
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result == null) return;
    await _persistEntryUpdate(
      goal,
      ChallengeGoalEntry(
        value: result,
        source: ChallengeEntrySource.manual,
        overridden: goal.autofillSource != ChallengeAutofillSource.none,
      ),
    );
  }

  Future<void> _editNoteGoal(
    ChallengeGoalDef goal,
    ChallengeGoalEntry current,
  ) async {
    final controller = TextEditingController(text: current.textValue);
    final result = await showDialog<String>(
      context: context,
      builder: (dialogCtx) => AlertDialog(
        title: Text(goal.label),
        content: TextField(
          controller: controller,
          autofocus: true,
          maxLength: 140,
          decoration: const InputDecoration(
            hintText: 'One line about today...',
            border: OutlineInputBorder(),
          ),
          textCapitalization: TextCapitalization.sentences,
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () =>
                Navigator.of(dialogCtx).pop(controller.text.trim()),
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result == null) return;
    await _persistEntryUpdate(
      goal,
      ChallengeGoalEntry(
        value: result,
        source: ChallengeEntrySource.manual,
        overridden: false,
      ),
      oneLineLog: result,
    );
  }

  Future<void> _showCalendarSettingsSheet() async {
    final adapter = widget.calendarSync;
    if (adapter == null) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text(
            'Google Calendar sync is not connected on this platform.',
          ),
        ),
      );
      return;
    }

    var draft = _calendarSettings;
    List<ChallengeCalendarOption> options = const <ChallengeCalendarOption>[];
    String? loadError;
    try {
      options = await adapter.listCalendars();
    } catch (e) {
      loadError =
          'Unable to load calendars. Sign in with Google and try again.';
    }
    if (!mounted) return;

    final result =
        await showModalBottomSheet<
          ({ChallengeCalendarSettings settings, bool syncNow})
        >(
          context: context,
          showDragHandle: true,
          isScrollControlled: true,
          builder: (sheetCtx) => StatefulBuilder(
            builder: (ctx, setSheetState) => SafeArea(
              top: false,
              child: SingleChildScrollView(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    Text(
                      'Calendar Sync (Read-only)',
                      style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'No titles, descriptions, or attendees are stored. '
                      'Caches only busy intervals and Gym-day flags locally.',
                      style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                        color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 12),
                    if (loadError != null)
                      Padding(
                        padding: const EdgeInsets.only(bottom: 12),
                        child: Text(
                          loadError,
                          style: TextStyle(
                            color: Theme.of(ctx).colorScheme.error,
                          ),
                        ),
                      ),
                    SwitchListTile(
                      contentPadding: EdgeInsets.zero,
                      title: const Text('Enable calendar-aware schedule'),
                      value: draft.enabled,
                      onChanged: (val) => setSheetState(
                        () => draft = draft.copyWith(enabled: val),
                      ),
                    ),
                    if (options.isNotEmpty) ...<Widget>[
                      const SizedBox(height: 8),
                      DropdownButtonFormField<String?>(
                        initialValue:
                            options.any((o) => o.id == draft.schoolCalendarId)
                            ? draft.schoolCalendarId
                            : null,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'School calendar',
                          helperText: 'Quiet hours & free windows',
                          border: OutlineInputBorder(),
                        ),
                        items: <DropdownMenuItem<String?>>[
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('None'),
                          ),
                          ...options.map(
                            (o) => DropdownMenuItem<String?>(
                              value: o.id,
                              child: Text(
                                o.summary,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (id) => setSheetState(
                          () => draft = id == null
                              ? draft.copyWith(clearSchoolCalendar: true)
                              : draft.copyWith(schoolCalendarId: id),
                        ),
                      ),
                      const SizedBox(height: 12),
                      DropdownButtonFormField<String?>(
                        initialValue:
                            options.any((o) => o.id == draft.gymCalendarId)
                            ? draft.gymCalendarId
                            : null,
                        isExpanded: true,
                        decoration: const InputDecoration(
                          labelText: 'Gym calendar',
                          helperText: 'Matches "gym" in event title',
                          border: OutlineInputBorder(),
                        ),
                        items: <DropdownMenuItem<String?>>[
                          const DropdownMenuItem<String?>(
                            value: null,
                            child: Text('None'),
                          ),
                          ...options.map(
                            (o) => DropdownMenuItem<String?>(
                              value: o.id,
                              child: Text(
                                o.summary,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ),
                          ),
                        ],
                        onChanged: (id) => setSheetState(
                          () => draft = id == null
                              ? draft.copyWith(clearGymCalendar: true)
                              : draft.copyWith(gymCalendarId: id),
                        ),
                      ),
                    ],
                    const SizedBox(height: 16),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () => Navigator.of(
                              sheetCtx,
                            ).pop((settings: draft, syncNow: true)),
                            icon: const Icon(Icons.sync),
                            label: const Text('Save & sync'),
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: FilledButton(
                            onPressed: () => Navigator.of(
                              sheetCtx,
                            ).pop((settings: draft, syncNow: false)),
                            child: const Text('Save'),
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
    if (result == null) return;

    var nextSettings = result.settings;
    await _repo.saveCalendarSettings(nextSettings);
    if (result.syncNow && nextSettings.enabled) {
      try {
        final synced = await adapter.syncRollingWindow(
          widget.store,
          nextSettings,
          force: true,
        );
        if (synced != null) {
          nextSettings = synced;
          await _repo.saveCalendarSettings(nextSettings);
        }
      } catch (_) {
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(
            const SnackBar(
              content: Text('Calendar sync failed. Using local cache.'),
            ),
          );
        }
      }
    }
    final refreshedCache = await _repo.loadCalendarDayCache(_todayKey);
    if (!mounted) return;
    setState(() {
      _calendarSettings = nextSettings;
      _todayCalendarCache = refreshedCache;
    });
    if (_selectedRun != null) {
      await _loadRunState(_selectedRun!);
      await _syncReminderNotification();
    }
  }

  Future<void> _showReminderSettingsSheet() async {
    var draft = _reminderSettings;
    final saved = await showModalBottomSheet<ChallengeReminderSettings>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (ctx, setSheetState) {
          final timeLabel =
              '${draft.hour.toString().padLeft(2, '0')}:${draft.minute.toString().padLeft(2, '0')}';
          return SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 24),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  Text(
                    'Daily Check-in Reminder',
                    style: Theme.of(ctx).textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'One daily alert summarizing all active challenges.',
                    style: Theme.of(ctx).textTheme.bodySmall?.copyWith(
                      color: Theme.of(ctx).colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 12),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Enable daily reminder'),
                    value: draft.enabled,
                    onChanged: (val) => setSheetState(
                      () => draft = draft.copyWith(enabled: val),
                    ),
                  ),
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    enabled: draft.enabled,
                    leading: const Icon(Icons.schedule),
                    title: const Text('Reminder time'),
                    trailing: Text(
                      timeLabel,
                      style: Theme.of(ctx).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onTap: () async {
                      final picked = await showTimePicker(
                        context: ctx,
                        initialTime: TimeOfDay(
                          hour: draft.hour,
                          minute: draft.minute,
                        ),
                      );
                      if (picked != null) {
                        setSheetState(
                          () => draft = draft.copyWith(
                            hour: picked.hour,
                            minute: picked.minute,
                          ),
                        );
                      }
                    },
                  ),
                  const SizedBox(height: 12),
                  FilledButton(
                    onPressed: () => Navigator.of(sheetCtx).pop(draft),
                    child: const Text('Save Reminder'),
                  ),
                ],
              ),
            ),
          );
        },
      ),
    );
    if (saved == null) return;
    await _repo.saveReminderSettings(saved);
    if (!mounted) return;
    setState(() => _reminderSettings = saved);
    await _syncReminderNotification();
  }

  String _formatNumber(double value) {
    return value == value.roundToDouble()
        ? value.round().toString()
        : value.toStringAsFixed(1);
  }

  Future<void> _showRunSwitcherSheet() async {
    final picked = await showModalBottomSheet<ChallengeRun>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                'Switch challenge',
                style: Theme.of(
                  sheetCtx,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
              ),
            ),
            ..._runs.map((r) {
              final selected = r.id == _selectedRun?.id;
              return ListTile(
                leading: Icon(
                  selected ? Icons.check_circle : Icons.circle_outlined,
                  color: selected
                      ? Theme.of(sheetCtx).colorScheme.primary
                      : null,
                ),
                title: Text(r.title, overflow: TextOverflow.ellipsis),
                subtitle: Text(
                  '${r.durationDays} days · started ${r.startDate}',
                ),
                onTap: () => Navigator.of(sheetCtx).pop(r),
              );
            }),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (picked == null || picked.id == _selectedRun?.id) return;
    await _loadRunState(picked);
  }

  Future<void> _showGoalActionsSheet(ChallengeGoalDef goal) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetCtx) => SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text(
                goal.label,
                style: Theme.of(
                  sheetCtx,
                ).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
              ),
            ),
            ListTile(
              leading: const Icon(Icons.alarm_outlined),
              title: const Text('Reminder times'),
              subtitle: goal.reminderTimes.isEmpty
                  ? const Text('None set')
                  : Text(goal.reminderTimes.join(', ')),
              onTap: () => Navigator.of(sheetCtx).pop('reminders'),
            ),
            ListTile(
              leading: Icon(
                Icons.archive_outlined,
                color: Theme.of(sheetCtx).colorScheme.error,
              ),
              title: Text(
                'Archive from today',
                style: TextStyle(color: Theme.of(sheetCtx).colorScheme.error),
              ),
              onTap: () => Navigator.of(sheetCtx).pop('archive'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    if (action == 'reminders') {
      await _editGoalReminderTimes(goal);
    } else if (action == 'archive') {
      await _archiveGoal(goal);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final run = _selectedRun;

    final Widget titleWidget;
    if (run == null) {
      titleWidget = const Text('Challenges');
    } else if (_runs.length > 1) {
      titleWidget = InkWell(
        onTap: _showRunSwitcherSheet,
        borderRadius: BorderRadius.circular(8),
        child: Padding(
          padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 2),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Flexible(child: Text(run.title, overflow: TextOverflow.ellipsis)),
              const SizedBox(width: 2),
              const Icon(Icons.arrow_drop_down, size: 22),
            ],
          ),
        ),
      );
    } else {
      titleWidget = Text(run.title, overflow: TextOverflow.ellipsis);
    }

    return Scaffold(
      appBar: AppBar(
        title: titleWidget,
        actions: <Widget>[
          IconButton(
            tooltip: run != null ? 'Edit blocks' : 'Challenge builder',
            icon: const Icon(Icons.dashboard_customize_outlined),
            onPressed: () => _openBuilder(editRun: run),
          ),
          PopupMenuButton<String>(
            tooltip: 'More',
            icon: const Icon(Icons.more_vert),
            onSelected: (action) {
              switch (action) {
                case 'calendar':
                  unawaited(_showCalendarSettingsSheet());
                case 'reminder':
                  unawaited(_showReminderSettingsSheet());
                case 'new_run':
                  unawaited(_startNewRunDialog());
                case 'delete_run':
                  if (run != null) unawaited(_confirmDeleteRun(run));
              }
            },
            itemBuilder: (_) => <PopupMenuEntry<String>>[
              if (widget.calendarSync != null)
                PopupMenuItem<String>(
                  value: 'calendar',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      _calendarSettings.enabled
                          ? Icons.event_available_outlined
                          : Icons.event_outlined,
                    ),
                    title: const Text('Calendar sync'),
                  ),
                ),
              PopupMenuItem<String>(
                value: 'reminder',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(
                    _reminderSettings.enabled
                        ? Icons.notifications_active_outlined
                        : Icons.notifications_none_outlined,
                  ),
                  title: const Text('Daily reminder'),
                ),
              ),
              const PopupMenuItem<String>(
                value: 'new_run',
                child: ListTile(
                  dense: true,
                  contentPadding: EdgeInsets.zero,
                  leading: Icon(Icons.add_circle_outline),
                  title: Text('New run'),
                ),
              ),
              if (run != null) ...<PopupMenuEntry<String>>[
                const PopupMenuDivider(),
                PopupMenuItem<String>(
                  value: 'delete_run',
                  child: ListTile(
                    dense: true,
                    contentPadding: EdgeInsets.zero,
                    leading: Icon(
                      Icons.delete_outline,
                      color: colorScheme.error,
                    ),
                    title: Text(
                      'Delete run',
                      style: TextStyle(color: colorScheme.error),
                    ),
                  ),
                ),
              ],
            ],
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : run == null
          ? _buildEmptyState(theme, colorScheme)
          : _buildRunContent(theme, colorScheme, run),
    );
  }

  Widget _buildEmptyState(ThemeData theme, ColorScheme colorScheme) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              Icons.check_circle_outline_rounded,
              size: 64,
              color: colorScheme.primary,
            ),
            const SizedBox(height: 16),
            Text(
              'No active challenge yet',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 8),
            Text(
              'Offline, ledger-only X/75 tracking with live read-only '
              'auto-fill from Food Trackr and OpenGym.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 24),
            FilledButton.icon(
              onPressed: _startNewRunDialog,
              icon: const Icon(Icons.play_arrow_rounded),
              label: const Text('Start 75-Day Challenge'),
            ),
            const SizedBox(height: 12),
            OutlinedButton.icon(
              onPressed: () => _openBuilder(),
              icon: const Icon(Icons.dashboard_customize_outlined),
              label: const Text('Open Challenge Builder'),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildRunContent(
    ThemeData theme,
    ColorScheme colorScheme,
    ChallengeRun run,
  ) {
    final eval = _todayEval;
    final ledger = _ledger;
    final isFrozen = _todayLog?.isFrozen == true;
    final usingCalendar = _calendarHasGymEvent != null;
    final usingProgramme = !usingCalendar && _activeProgrammeWeekdays != null;
    final isGymDay =
        eval?.isGymDay ??
        run.isGymDayFor(
          _todayKey,
          calendarHasGymEvent: _calendarHasGymEvent,
          activeProgrammeWeekdays: _activeProgrammeWeekdays,
        );
    final rhythmLabel = isGymDay ? 'Gym Day' : 'Rest Day';
    final rhythmTooltip = usingCalendar
        ? 'From Google Calendar'
        : (usingProgramme
              ? 'From OpenGym schedule'
              : 'Tap to switch Gym / Rest');
    final freeGaps = _todayBusyBlocks.isNotEmpty
        ? ChallengeCalendarPlanner.findFreeGaps(_todayBusyBlocks)
        : const <ChallengeFreeGap>[];

    // Group active goals by category while preserving builder sort order.
    final groupedGoals = <String, List<ChallengeGoalEvaluation>>{};
    for (final item in eval?.goals ?? const <ChallengeGoalEvaluation>[]) {
      final category = item.goal.category.trim().isEmpty
          ? 'General'
          : item.goal.category.trim();
      groupedGoals
          .putIfAbsent(category, () => <ChallengeGoalEvaluation>[])
          .add(item);
    }

    final completedCount = eval?.completedCount ?? 0;
    final totalCount = eval?.totalCount ?? 0;
    final allDone = totalCount > 0 && completedCount == totalCount;

    return RefreshIndicator(
      onRefresh: () => _loadRunState(run),
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: <Widget>[
          _buildCompactProgressStrip(
            theme: theme,
            colorScheme: colorScheme,
            run: run,
            ledger: ledger,
            dayNumber: eval?.dayNumber ?? 1,
            completedCount: completedCount,
            totalCount: totalCount,
            isGymDay: isGymDay,
            rhythmLabel: rhythmLabel,
            rhythmTooltip: rhythmTooltip,
            canToggleRhythm: !usingCalendar && !usingProgramme,
          ),
          if (freeGaps.isNotEmpty) ...<Widget>[
            const SizedBox(height: 8),
            _buildCollapsibleFreeGaps(theme, colorScheme, freeGaps, run),
          ],
          const SizedBox(height: 16),
          if (groupedGoals.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 32, horizontal: 16),
              child: Center(
                child: Text(
                  'No items active today.',
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            )
          else
            for (final entry in groupedGoals.entries) ...<Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 0, 4, 6),
                child: Text(
                  entry.key.toUpperCase(),
                  style: theme.textTheme.labelSmall?.copyWith(
                    letterSpacing: 0.9,
                    fontWeight: FontWeight.w700,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
              Container(
                decoration: BoxDecoration(
                  color: colorScheme.surfaceContainerLow,
                  borderRadius: BorderRadius.circular(14),
                ),
                clipBehavior: Clip.antiAlias,
                child: Column(
                  children: <Widget>[
                    for (var i = 0; i < entry.value.length; i++) ...<Widget>[
                      if (i > 0)
                        Divider(
                          height: 1,
                          indent: 52,
                          color: colorScheme.outlineVariant.withValues(
                            alpha: 0.35,
                          ),
                        ),
                      _buildChecklistRow(theme, colorScheme, entry.value[i]),
                    ],
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
          const SizedBox(height: 2),
          Row(
            children: <Widget>[
              TextButton.icon(
                onPressed: _addGoal,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('Add item'),
              ),
              const Spacer(),
              TextButton.icon(
                onPressed: _freezeTodayCheckIn,
                style: allDone && !isFrozen
                    ? TextButton.styleFrom(foregroundColor: colorScheme.primary)
                    : TextButton.styleFrom(
                        foregroundColor: colorScheme.onSurfaceVariant,
                      ),
                icon: Icon(
                  isFrozen ? Icons.lock : Icons.lock_open_outlined,
                  size: 16,
                ),
                label: Text(isFrozen ? 'Locked · Re-lock' : 'Lock day'),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildCompactProgressStrip({
    required ThemeData theme,
    required ColorScheme colorScheme,
    required ChallengeRun run,
    required ChallengeLedgerSummary? ledger,
    required int dayNumber,
    required int completedCount,
    required int totalCount,
    required bool isGymDay,
    required String rhythmLabel,
    required String rhythmTooltip,
    required bool canToggleRhythm,
  }) {
    return Container(
      padding: const EdgeInsets.fromLTRB(14, 10, 10, 10),
      decoration: BoxDecoration(
        color: colorScheme.primaryContainer.withValues(alpha: 0.35),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Text(
                '${ledger?.completedDays ?? 0} / ${run.durationDays}',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Day $dayNumber · $completedCount/$totalCount done',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
              Tooltip(
                message: rhythmTooltip,
                child: ActionChip(
                  visualDensity: VisualDensity.compact,
                  materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                  label: Text(
                    rhythmLabel,
                    style: theme.textTheme.labelSmall?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  avatar: Icon(
                    isGymDay ? Icons.fitness_center : Icons.directions_walk,
                    size: 14,
                  ),
                  onPressed: !canToggleRhythm
                      ? null
                      : () async {
                          final shifted = run.copyWith(
                            anchorDate: _todayKey,
                            dayRhythm: isGymDay
                                ? ChallengeDayRhythm.gymOnEvenDays
                                : ChallengeDayRhythm.gymOnOddDays,
                          );
                          await _repo.saveRun(shifted);
                          await _loadAll(preferRunId: shifted.id);
                        },
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          ClipRRect(
            borderRadius: BorderRadius.circular(3),
            child: LinearProgressIndicator(
              value: ledger?.progress ?? 0,
              minHeight: 4,
            ),
          ),
        ],
      ),
    );
  }

  ChallengeGoalDef? _matchGoalForSuggestion(String keyword) {
    final lower = keyword.toLowerCase();
    for (final g in _runGoals) {
      if (g.isActiveOn(_todayKey) && g.label.toLowerCase().contains(lower)) {
        return g;
      }
    }
    return null;
  }

  Widget _buildCollapsibleFreeGaps(
    ThemeData theme,
    ColorScheme colorScheme,
    List<ChallengeFreeGap> gaps,
    ChallengeRun run,
  ) {
    final suggestionSpecs = <(String label, String keyword)>[
      ('Outdoor block', 'outdoor'),
      ('Meal-prep lunch', 'lunch'),
      ('Read coding book', 'coding'),
    ];
    final count = gaps.length > suggestionSpecs.length
        ? suggestionSpecs.length
        : gaps.length;

    return Container(
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: () => setState(() => _freeGapsExpanded = !_freeGapsExpanded),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: <Widget>[
                  Icon(Icons.schedule, size: 16, color: colorScheme.primary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '$count free ${count == 1 ? "window" : "windows"} today · Suggest reminders',
                      style: theme.textTheme.labelMedium?.copyWith(
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Icon(
                    _freeGapsExpanded ? Icons.expand_less : Icons.expand_more,
                    size: 18,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ],
              ),
            ),
          ),
          if (_freeGapsExpanded)
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 0, 12, 10),
              child: Wrap(
                spacing: 8,
                runSpacing: 6,
                children: <Widget>[
                  for (var i = 0; i < count; i++)
                    () {
                      final gap = gaps[i];
                      final (label, keyword) = suggestionSpecs[i];
                      final matchedGoal = _matchGoalForSuggestion(keyword);
                      return ActionChip(
                        visualDensity: VisualDensity.compact,
                        avatar: const Icon(Icons.alarm_add, size: 15),
                        label: Text('$label · ${gap.formattedRange}'),
                        onPressed: matchedGoal == null
                            ? null
                            : () async {
                                final updated =
                                    normalizeChallengeReminderTimes(<String>[
                                      ...matchedGoal.reminderTimes,
                                      gap.formattedStart,
                                    ]);
                                await _repo.updateGoalReminderTimes(
                                  matchedGoal,
                                  updated,
                                );
                                await _loadRunState(run);
                                await _syncReminderNotification();
                                if (!mounted) return;
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(
                                      'Reminder for "${matchedGoal.label}" set at ${gap.formattedStart}.',
                                    ),
                                  ),
                                );
                              },
                      );
                    }(),
                ],
              ),
            ),
        ],
      ),
    );
  }

  String _autofillSourceLabel(ChallengeAutofillSource source) {
    return switch (source) {
      ChallengeAutofillSource.foodCalories ||
      ChallengeAutofillSource.foodHydration => 'Food Trackr',
      ChallengeAutofillSource.openGymWorkout => 'OpenGym',
      ChallengeAutofillSource.none => '',
    };
  }

  Widget _buildChecklistRow(
    ThemeData theme,
    ColorScheme colorScheme,
    ChallengeGoalEvaluation item,
  ) {
    final goal = item.goal;
    final entry = item.entry;
    final isDone = item.isComplete;

    final onTap = switch (goal.type) {
      ChallengeGoalType.boolean => () => unawaited(
        _persistEntryUpdate(
          goal,
          ChallengeGoalEntry(
            value: !entry.boolValue,
            source: ChallengeEntrySource.manual,
            overridden: goal.autofillSource != ChallengeAutofillSource.none,
          ),
        ),
      ),
      ChallengeGoalType.numeric => () => unawaited(
        _editNumericGoal(goal, entry),
      ),
      ChallengeGoalType.note => () => unawaited(_editNoteGoal(goal, entry)),
    };

    final metaParts = <String>[];
    if (goal.type == ChallengeGoalType.note) {
      metaParts.add(
        entry.textValue.isNotEmpty ? entry.textValue : 'Tap to write note',
      );
    }
    if (goal.autofillSource != ChallengeAutofillSource.none) {
      metaParts.add(
        entry.overridden
            ? 'Manual override'
            : _autofillSourceLabel(goal.autofillSource),
      );
    }
    if (goal.reminderTimes.isNotEmpty) {
      metaParts.add(goal.reminderTimes.join(', '));
    }

    Widget? trailingMetric;
    if (goal.type == ChallengeGoalType.numeric) {
      final val = entry.numericValue;
      final unit = goal.unit ?? '';
      final targetStr = goal.targetValue != null
          ? _formatNumber(goal.targetValue!)
          : '';
      final label = val != null
          ? (targetStr.isNotEmpty
                ? '${_formatNumber(val)} / $targetStr'
                : '${_formatNumber(val)} $unit'.trim())
          : (targetStr.isNotEmpty
                ? '${goal.isUpperBound ? "≤" : ""}$targetStr $unit'.trim()
                : 'Log');
      trailingMetric = Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        decoration: BoxDecoration(
          color: isDone
              ? colorScheme.primaryContainer.withValues(alpha: 0.7)
              : colorScheme.surfaceContainerHighest,
          borderRadius: BorderRadius.circular(8),
        ),
        child: Text(
          label,
          style: theme.textTheme.labelSmall?.copyWith(
            fontWeight: FontWeight.w600,
            color: isDone
                ? colorScheme.onPrimaryContainer
                : colorScheme.onSurfaceVariant,
          ),
        ),
      );
    } else if (goal.reminderTimes.isNotEmpty) {
      trailingMetric = Icon(
        Icons.notifications_none,
        size: 16,
        color: colorScheme.onSurfaceVariant,
      );
    }

    return InkWell(
      onTap: onTap,
      onLongPress: () => unawaited(_showGoalActionsSheet(goal)),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        child: Row(
          children: <Widget>[
            Icon(
              isDone
                  ? Icons.check_circle_rounded
                  : Icons.radio_button_unchecked_rounded,
              size: 24,
              color: isDone
                  ? colorScheme.primary
                  : colorScheme.onSurfaceVariant.withValues(alpha: 0.75),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    goal.label,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: isDone
                          ? colorScheme.onSurfaceVariant
                          : colorScheme.onSurface,
                      decoration: isDone ? TextDecoration.lineThrough : null,
                      decorationColor: colorScheme.onSurfaceVariant.withValues(
                        alpha: 0.6,
                      ),
                    ),
                  ),
                  if (metaParts.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 2),
                    Text(
                      metaParts.join(' · '),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            if (trailingMetric != null) ...<Widget>[
              const SizedBox(width: 8),
              trailingMetric,
            ],
          ],
        ),
      ),
    );
  }
}
