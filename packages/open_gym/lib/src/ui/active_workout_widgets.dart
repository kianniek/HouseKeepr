part of 'active_workout_screen.dart';

class _PausedWorkoutBanner extends StatelessWidget {
  const _PausedWorkoutBanner({required this.onResume});

  final VoidCallback onResume;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 6, 16, 4),
      child: Card(
        color: colorScheme.tertiaryContainer,
        margin: EdgeInsets.zero,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          child: Row(
            children: <Widget>[
              CircleAvatar(
                radius: 18,
                backgroundColor: colorScheme.tertiary,
                foregroundColor: colorScheme.onTertiary,
                child: const Icon(Icons.pause, size: 18),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Workout paused',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colorScheme.onTertiaryContainer,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Text(
                      'The clock and the rest wait for you.',
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: colorScheme.onTertiaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              FilledButton.icon(
                onPressed: onResume,
                icon: const Icon(Icons.play_arrow, size: 18),
                label: const Text('Resume'),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RestTimerBanner extends StatelessWidget {
  const _RestTimerBanner({
    required this.remainingSeconds,
    required this.totalSeconds,
    required this.formattedTime,
    required this.isPaused,
    required this.onTogglePause,
    required this.onPickTime,
    required this.onAdjust,
    required this.onSkip,
  });

  final int remainingSeconds;
  final int totalSeconds;
  final String formattedTime;
  final bool isPaused;
  final VoidCallback onTogglePause;
  final VoidCallback onPickTime;
  final ValueChanged<int> onAdjust;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final progress = totalSeconds > 0 ? remainingSeconds / totalSeconds : 0.0;

    return Material(
      color: colorScheme.secondaryContainer,
      elevation: 4,
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            LinearProgressIndicator(value: progress.clamp(0.0, 1.0)),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
              child: Row(
                children: <Widget>[
                  InkWell(
                    borderRadius: BorderRadius.circular(10),
                    onTap: onPickTime,
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 4,
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          Icon(
                            Icons.timer_outlined,
                            size: 18,
                            color: colorScheme.onSecondaryContainer,
                          ),
                          const SizedBox(width: 6),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              Row(
                                mainAxisSize: MainAxisSize.min,
                                children: <Widget>[
                                  Text(
                                    'Rest',
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colorScheme.onSecondaryContainer,
                                    ),
                                  ),
                                  Icon(
                                    Icons.keyboard_arrow_down,
                                    size: 14,
                                    color: colorScheme.onSecondaryContainer,
                                  ),
                                ],
                              ),
                              Text(
                                formattedTime,
                                style: theme.textTheme.titleMedium?.copyWith(
                                  color: colorScheme.onSecondaryContainer,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ),
                  const Spacer(),
                  IconButton.filledTonal(
                    tooltip: isPaused ? 'Resume' : 'Pause',
                    icon: Icon(isPaused ? Icons.play_arrow : Icons.pause),
                    onPressed: onTogglePause,
                  ),
                  const SizedBox(width: 4),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => onAdjust(-15),
                    child: const Text('-15s'),
                  ),
                  TextButton(
                    style: TextButton.styleFrom(
                      visualDensity: VisualDensity.compact,
                    ),
                    onPressed: () => onAdjust(15),
                    child: const Text('+15s'),
                  ),
                  FilledButton.tonal(
                    onPressed: onSkip,
                    child: const Text('Skip'),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Color? _colourTagColor(String? tag, ColorScheme colorScheme) {
  return switch (tag) {
    'red' => colorScheme.error,
    'orange' => Colors.orange,
    'green' => Colors.green,
    'blue' => Colors.blue,
    'purple' => Colors.purple,
    _ => null,
  };
}

String _effortDisplayText(ExerciseSet set, String effortMode) {
  if (effortMode == 'rpe') {
    if (set.rpe == null || set.rpe! < 0) return '—';
    return set.rpe! % 1 == 0
        ? set.rpe!.toInt().toString()
        : set.rpe!.toStringAsFixed(1);
  }
  if (set.rir == null || set.rir! < 0) return '—';
  if (set.rir == 0 && set.rpe == 9.5) return '0.5';
  if (set.rir! >= 4) return '4+';
  return '${set.rir}';
}

Color _effortCellColor(ExerciseSet set, String effortMode, ColorScheme cs) {
  if (effortMode == 'rpe') {
    final rpe = set.rpe;
    if (rpe == null || rpe < 0) return cs.surfaceContainerHighest;
    if (rpe >= 9.5) return cs.errorContainer;
    if (rpe >= 8.5) return cs.tertiaryContainer;
    if (rpe >= 7.5) return cs.secondaryContainer;
    return cs.surfaceContainerHighest;
  }
  final rir = set.rir;
  if (rir == null || rir < 0) return cs.surfaceContainerHighest;
  if (rir == 0) return cs.errorContainer;
  if (rir == 1) return cs.tertiaryContainer;
  if (rir == 2) return cs.secondaryContainer;
  return cs.surfaceContainerHighest;
}

class _StepperSetRow extends StatelessWidget {
  const _StepperSetRow({
    super.key,
    required this.setNumber,
    required this.set,
    required this.mode,
    required this.prs,
    required this.effortMode,
    this.plateHint,
    this.autoStartTimer = false,
    this.rateWarmupsToo = false,
    this.keepTimingAfterTarget = true,
    this.weightDecimals = 1,
    this.onWeightMinus,
    this.onWeightPlus,
    required this.onWeightChanged,
    required this.onRepsChanged,
    required this.onDurationChanged,
    required this.onOpenEffortModal,
    required this.onOpenSetMenu,
    required this.onUpdateDrops,
    required this.onUpdateClusters,
    required this.onToggleDone,
    required this.onDelete,
  });

  final int setNumber;
  final ExerciseSet set;
  final ExerciseMode mode;
  final List<RecordKind> prs;
  final String effortMode;
  final String? plateHint;
  final bool autoStartTimer;
  final bool rateWarmupsToo;
  final bool keepTimingAfterTarget;
  final int weightDecimals;
  final VoidCallback? onWeightMinus;
  final VoidCallback? onWeightPlus;
  final ValueChanged<double> onWeightChanged;
  final ValueChanged<int> onRepsChanged;
  final ValueChanged<int> onDurationChanged;
  final VoidCallback onOpenEffortModal;
  final VoidCallback onOpenSetMenu;
  final ValueChanged<List<SetDrop>> onUpdateDrops;
  final ValueChanged<List<SetCluster>> onUpdateClusters;
  final VoidCallback onToggleDone;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final tagColor = _colourTagColor(set.colourTag, colorScheme);
    final isTimeMode = mode == ExerciseMode.time || mode == ExerciseMode.cardio;
    final timeVal = set.durationSeconds ?? set.reps;

    final metaBadges = <String>[
      if (set.isFailure) 'Failure',
      if (set.tempo != null && set.tempo!.isNotEmpty) 'Tempo ${set.tempo}',
      if (set.restOverrideSeconds != null)
        'Rest ${formatRestLabel(set.restOverrideSeconds!)}',
      if (set.note != null && set.note!.isNotEmpty) set.note!,
    ];

    return Container(
      decoration: tagColor != null
          ? BoxDecoration(
              border: Border(left: BorderSide(color: tagColor, width: 3)),
            )
          : null,
      padding: EdgeInsets.only(
        left: tagColor != null ? 6 : 0,
        top: 5,
        bottom: 5,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              SizedBox(
                width: 36,
                child: InkWell(
                  onTap: onOpenSetMenu,
                  onLongPress: onDelete,
                  borderRadius: BorderRadius.circular(18),
                  child: CircleAvatar(
                    radius: 15,
                    backgroundColor: set.isFailure
                        ? colorScheme.errorContainer
                        : colorScheme.surfaceContainerHighest,
                    child: prs.isNotEmpty
                        ? Icon(
                            Icons.emoji_events,
                            size: 16,
                            color: colorScheme.primary,
                          )
                        : Text(
                            set.isWarmup ? 'W' : '$setNumber',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: set.isFailure
                                  ? colorScheme.onErrorContainer
                                  : null,
                              fontWeight: set.isFailure
                                  ? FontWeight.w700
                                  : null,
                            ),
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _NumericStepperPill(
                  displayText: set.weight % 1 == 0
                      ? set.weight.toInt().toString()
                      : double.parse(
                          set.weight.toStringAsFixed(
                            weightDecimals.clamp(1, 2),
                          ),
                        ).toString(),
                  allowDecimal: true,
                  onMinus:
                      onWeightMinus ??
                      () => onWeightChanged(
                        (set.weight - 1).clamp(0, 9999).toDouble(),
                      ),
                  onPlus:
                      onWeightPlus ??
                      () => onWeightChanged(
                        (set.weight + 1).clamp(0, 9999).toDouble(),
                      ),
                  onSubmitted: (raw) {
                    final parsed = double.tryParse(raw.replaceAll(',', '.'));
                    if (parsed != null && parsed >= 0) {
                      onWeightChanged(parsed.clamp(0, 9999).toDouble());
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: _NumericStepperPill(
                  displayText: isTimeMode ? '$timeVal' : '${set.reps}',
                  onMinus: () {
                    if (isTimeMode) {
                      onDurationChanged((timeVal - 5).clamp(0, 3600));
                    } else {
                      onRepsChanged((set.reps - 1).clamp(0, 999));
                    }
                  },
                  onPlus: () {
                    if (isTimeMode) {
                      onDurationChanged((timeVal + 5).clamp(0, 3600));
                    } else {
                      onRepsChanged(set.reps + 1);
                    }
                  },
                  onSubmitted: (raw) {
                    final parsed = int.tryParse(raw);
                    if (parsed != null && parsed >= 0) {
                      if (isTimeMode) {
                        onDurationChanged(parsed.clamp(0, 3600));
                      } else {
                        onRepsChanged(parsed.clamp(0, 999));
                      }
                    }
                  },
                ),
              ),
              if (effortMode != 'off') ...<Widget>[
                const SizedBox(width: 8),
                if (!set.isWarmup || rateWarmupsToo)
                  SizedBox(
                    width: 44,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: onOpenEffortModal,
                      child: Container(
                        height: 38,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: _effortCellColor(set, effortMode, colorScheme),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: Text(
                          _effortDisplayText(set, effortMode),
                          style: theme.textTheme.labelLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  )
                else
                  const SizedBox(width: 44),
              ],
              const SizedBox(width: 8),
              InkWell(
                onTap: onToggleDone,
                borderRadius: BorderRadius.circular(20),
                child: Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: set.isCompleted
                        ? colorScheme.primary
                        : Colors.transparent,
                    border: Border.all(
                      color: set.isCompleted
                          ? colorScheme.primary
                          : colorScheme.outline,
                      width: 2,
                    ),
                  ),
                  child: set.isCompleted
                      ? Icon(
                          Icons.check,
                          size: 18,
                          color: colorScheme.onPrimary,
                        )
                      : null,
                ),
              ),
            ],
          ),
          if (mode == ExerciseMode.time && !set.isCompleted)
            Padding(
              padding: const EdgeInsets.only(left: 42, top: 4),
              child: _WorkHoldTimerChip(
                targetSeconds: timeVal > 0 ? timeVal : 30,
                autoStart: autoStartTimer,
                keepTimingAfterTarget: keepTimingAfterTarget,
                onCompleted: onToggleDone,
              ),
            ),
          if (plateHint != null) ...<Widget>[
            const SizedBox(height: 3),
            Padding(
              padding: const EdgeInsets.only(left: 42),
              child: Text(
                plateHint!,
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ],
          if (metaBadges.isNotEmpty) ...<Widget>[
            const SizedBox(height: 3),
            Padding(
              padding: const EdgeInsets.only(left: 42),
              child: Text(
                metaBadges.join(' • '),
                style: theme.textTheme.labelSmall?.copyWith(
                  color: colorScheme.primary,
                ),
              ),
            ),
          ],
          for (var dIdx = 0; dIdx < set.drops.length; dIdx++)
            Padding(
              padding: const EdgeInsets.only(left: 42, top: 6),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 48,
                    child: Text(
                      'Drop ${dIdx + 1}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.tertiary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    child: _NumericStepperPill(
                      displayText: set.drops[dIdx].weight % 1 == 0
                          ? set.drops[dIdx].weight.toInt().toString()
                          : set.drops[dIdx].weight.toStringAsFixed(1),
                      allowDecimal: true,
                      onMinus: () {
                        final next = List<SetDrop>.from(set.drops);
                        next[dIdx] = SetDrop(
                          weight: (next[dIdx].weight - 2.5)
                              .clamp(0, 9999)
                              .toDouble(),
                          reps: next[dIdx].reps,
                        );
                        onUpdateDrops(next);
                      },
                      onPlus: () {
                        final next = List<SetDrop>.from(set.drops);
                        next[dIdx] = SetDrop(
                          weight: (next[dIdx].weight + 2.5)
                              .clamp(0, 9999)
                              .toDouble(),
                          reps: next[dIdx].reps,
                        );
                        onUpdateDrops(next);
                      },
                    ),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: _NumericStepperPill(
                      displayText: '${set.drops[dIdx].reps}',
                      onMinus: () {
                        final next = List<SetDrop>.from(set.drops);
                        next[dIdx] = SetDrop(
                          weight: next[dIdx].weight,
                          reps: (next[dIdx].reps - 1).clamp(0, 999),
                        );
                        onUpdateDrops(next);
                      },
                      onPlus: () {
                        final next = List<SetDrop>.from(set.drops);
                        next[dIdx] = SetDrop(
                          weight: next[dIdx].weight,
                          reps: next[dIdx].reps + 1,
                        );
                        onUpdateDrops(next);
                      },
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () {
                      final next = List<SetDrop>.from(set.drops)
                        ..removeAt(dIdx);
                      onUpdateDrops(next);
                    },
                  ),
                ],
              ),
            ),
          for (var cIdx = 0; cIdx < set.clusters.length; cIdx++)
            Padding(
              padding: const EdgeInsets.only(left: 42, top: 6),
              child: Row(
                children: <Widget>[
                  SizedBox(
                    width: 56,
                    child: Text(
                      'Burst ${cIdx + 1}',
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.secondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  Expanded(
                    child: _NumericStepperPill(
                      displayText: '${set.clusters[cIdx].reps}',
                      onMinus: () {
                        final next = List<SetCluster>.from(set.clusters);
                        next[cIdx] = SetCluster(
                          reps: (next[cIdx].reps - 1).clamp(0, 999),
                          restSeconds: next[cIdx].restSeconds,
                        );
                        onUpdateClusters(next);
                      },
                      onPlus: () {
                        final next = List<SetCluster>.from(set.clusters);
                        next[cIdx] = SetCluster(
                          reps: next[cIdx].reps + 1,
                          restSeconds: next[cIdx].restSeconds,
                        );
                        onUpdateClusters(next);
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  Text(
                    '${set.clusters[cIdx].restSeconds}s rest',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  IconButton(
                    visualDensity: VisualDensity.compact,
                    icon: const Icon(Icons.close, size: 16),
                    onPressed: () {
                      final next = List<SetCluster>.from(set.clusters)
                        ..removeAt(cIdx);
                      onUpdateClusters(next);
                    },
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}

class _WorkHoldTimerChip extends StatefulWidget {
  const _WorkHoldTimerChip({
    required this.targetSeconds,
    required this.autoStart,
    this.keepTimingAfterTarget = true,
    required this.onCompleted,
  });

  final int targetSeconds;
  final bool autoStart;
  final bool keepTimingAfterTarget;
  final VoidCallback onCompleted;

  @override
  State<_WorkHoldTimerChip> createState() => _WorkHoldTimerChipState();
}

class _WorkHoldTimerChipState extends State<_WorkHoldTimerChip> {
  Timer? _timer;
  late int _remaining = widget.targetSeconds;
  int _overtimeSeconds = 0;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    if (widget.autoStart) {
      _start();
    }
  }

  @override
  void didUpdateWidget(covariant _WorkHoldTimerChip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_running && oldWidget.targetSeconds != widget.targetSeconds) {
      _remaining = widget.targetSeconds;
      _overtimeSeconds = 0;
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _start() {
    _timer?.cancel();
    setState(() => _running = true);
    _timer = Timer.periodic(const Duration(seconds: 1), (t) {
      if (!mounted) {
        t.cancel();
        return;
      }
      if (_remaining > 1) {
        setState(() => _remaining--);
      } else if (_remaining == 1) {
        if (!widget.keepTimingAfterTarget) {
          t.cancel();
          setState(() {
            _remaining = 0;
            _running = false;
          });
          widget.onCompleted();
        } else {
          setState(() => _remaining = 0);
        }
      } else if (widget.keepTimingAfterTarget) {
        setState(() => _overtimeSeconds++);
      }
    });
  }

  void _pause() {
    _timer?.cancel();
    setState(() => _running = false);
  }

  void _finishHold() {
    _timer?.cancel();
    setState(() => _running = false);
    widget.onCompleted();
  }

  void _reset() {
    _timer?.cancel();
    setState(() {
      _running = false;
      _remaining = widget.targetSeconds;
      _overtimeSeconds = 0;
    });
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final inOvertime = _remaining == 0 && widget.keepTimingAfterTarget;
    final displaySeconds = inOvertime ? _overtimeSeconds : _remaining;
    final mm = (displaySeconds ~/ 60).toString().padLeft(2, '0');
    final ss = (displaySeconds % 60).toString().padLeft(2, '0');
    final label = inOvertime ? 'Hold +$mm:$ss' : 'Hold $mm:$ss';

    return Row(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        ActionChip(
          avatar: Icon(
            _running ? Icons.pause : Icons.play_arrow,
            size: 16,
            color: colorScheme.primary,
          ),
          label: Text(label),
          onPressed: _running ? _pause : _start,
        ),
        if (inOvertime)
          IconButton(
            tooltip: 'Finish hold',
            visualDensity: VisualDensity.compact,
            icon: Icon(Icons.check, size: 16, color: colorScheme.primary),
            onPressed: _finishHold,
          ),
        if (_remaining != widget.targetSeconds || _overtimeSeconds > 0)
          IconButton(
            tooltip: 'Reset hold timer',
            visualDensity: VisualDensity.compact,
            icon: const Icon(Icons.replay, size: 16),
            onPressed: _reset,
          ),
      ],
    );
  }
}

class _NumericStepperPill extends StatefulWidget {
  const _NumericStepperPill({
    required this.displayText,
    required this.onMinus,
    required this.onPlus,
    this.onSubmitted,
    this.allowDecimal = false,
  });

  final String displayText;
  final VoidCallback onMinus;
  final VoidCallback onPlus;
  final ValueChanged<String>? onSubmitted;
  final bool allowDecimal;

  @override
  State<_NumericStepperPill> createState() => _NumericStepperPillState();
}

class _NumericStepperPillState extends State<_NumericStepperPill> {
  bool _isEditing = false;
  late final TextEditingController _textController = TextEditingController();
  late final FocusNode _focusNode = FocusNode();

  @override
  void initState() {
    super.initState();
    _focusNode.addListener(_handleFocusChange);
  }

  @override
  void dispose() {
    _focusNode.removeListener(_handleFocusChange);
    _focusNode.dispose();
    _textController.dispose();
    super.dispose();
  }

  void _handleFocusChange() {
    if (!_focusNode.hasFocus && _isEditing) {
      _commitEdit();
    }
  }

  void _startEditing() {
    setState(() {
      _isEditing = true;
      _textController.text = widget.displayText;
      _textController.selection = TextSelection(
        baseOffset: 0,
        extentOffset: widget.displayText.length,
      );
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _focusNode.requestFocus();
      }
    });
  }

  void _commitEdit() {
    if (!_isEditing) return;
    final text = _textController.text.trim();
    setState(() => _isEditing = false);
    if (text.isNotEmpty) {
      widget.onSubmitted?.call(text);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final numberStyle = theme.textTheme.titleSmall?.copyWith(
      fontWeight: FontWeight.w600,
    );

    return Container(
      height: 38,
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        children: <Widget>[
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 38),
            icon: const Icon(Icons.remove, size: 16),
            onPressed: widget.onMinus,
          ),
          Expanded(
            child: _isEditing
                ? TextField(
                    controller: _textController,
                    focusNode: _focusNode,
                    textAlign: TextAlign.center,
                    style: numberStyle,
                    keyboardType: TextInputType.numberWithOptions(
                      decimal: widget.allowDecimal,
                    ),
                    textInputAction: TextInputAction.done,
                    inputFormatters: <TextInputFormatter>[
                      if (widget.allowDecimal)
                        FilteringTextInputFormatter.allow(
                          RegExp(r'^\d*[.,]?\d*'),
                        )
                      else
                        FilteringTextInputFormatter.digitsOnly,
                    ],
                    decoration: const InputDecoration(
                      border: InputBorder.none,
                      isDense: true,
                      contentPadding: EdgeInsets.zero,
                    ),
                    onSubmitted: (_) => _commitEdit(),
                    onTapOutside: (_) => _focusNode.unfocus(),
                  )
                : InkWell(
                    onTap: widget.onSubmitted != null ? _startEditing : null,
                    borderRadius: BorderRadius.circular(6),
                    child: SizedBox(
                      height: 38,
                      child: Center(
                        child: Text(widget.displayText, style: numberStyle),
                      ),
                    ),
                  ),
          ),
          IconButton(
            padding: EdgeInsets.zero,
            constraints: const BoxConstraints(minWidth: 32, minHeight: 38),
            icon: const Icon(Icons.add, size: 16),
            onPressed: widget.onPlus,
          ),
        ],
      ),
    );
  }
}
