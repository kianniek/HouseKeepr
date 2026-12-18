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
    required this.onAdjust,
    required this.onSkip,
  });

  final int remainingSeconds;
  final int totalSeconds;
  final String formattedTime;
  final ValueChanged<int> onAdjust;
  final VoidCallback onSkip;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final progress = totalSeconds > 0 ? remainingSeconds / totalSeconds : 0.0;

    return Material(
      color: colorScheme.secondaryContainer,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: <Widget>[
                Icon(
                  Icons.timer_outlined,
                  color: colorScheme.onSecondaryContainer,
                ),
                const SizedBox(width: 8),
                Text(
                  'Rest $formattedTime',
                  style: theme.textTheme.titleSmall?.copyWith(
                    color: colorScheme.onSecondaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const Spacer(),
                TextButton(
                  onPressed: () => onAdjust(-15),
                  child: const Text('-15s'),
                ),
                TextButton(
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
          LinearProgressIndicator(value: progress.clamp(0.0, 1.0)),
        ],
      ),
    );
  }
}

class _StepperSetRow extends StatelessWidget {
  const _StepperSetRow({
    super.key,
    required this.setNumber,
    required this.set,
    required this.prs,
    required this.effortMode,
    this.plateHint,
    required this.onWeightChanged,
    required this.onRepsChanged,
    required this.onEffortChanged,
    required this.onToggleWarmup,
    required this.onToggleDone,
    required this.onDelete,
  });

  final int setNumber;
  final ExerciseSet set;
  final List<RecordKind> prs;
  final String effortMode;
  final String? plateHint;
  final ValueChanged<double> onWeightChanged;
  final ValueChanged<int> onRepsChanged;
  final ValueChanged<int> onEffortChanged;
  final VoidCallback onToggleWarmup;
  final VoidCallback onToggleDone;
  final VoidCallback onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Row(
            children: <Widget>[
              SizedBox(
                width: 36,
                child: InkWell(
                  onTap: onToggleWarmup,
                  onLongPress: onDelete,
                  borderRadius: BorderRadius.circular(18),
                  child: CircleAvatar(
                    radius: 15,
                    backgroundColor: colorScheme.surfaceContainerHighest,
                    child: prs.isNotEmpty
                        ? Icon(
                            Icons.emoji_events,
                            size: 16,
                            color: colorScheme.primary,
                          )
                        : Text(
                            set.isWarmup ? 'W' : '$setNumber',
                            style: theme.textTheme.labelMedium,
                          ),
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Expanded(
                child: _NumericStepperPill(
                  displayText: set.weight % 1 == 0
                      ? set.weight.toInt().toString()
                      : set.weight.toStringAsFixed(1),
                  allowDecimal: true,
                  onMinus: () => onWeightChanged(
                    (set.weight - 1).clamp(0, 9999).toDouble(),
                  ),
                  onPlus: () => onWeightChanged(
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
                  displayText: '${set.reps}',
                  onMinus: () => onRepsChanged((set.reps - 1).clamp(0, 999)),
                  onPlus: () => onRepsChanged(set.reps + 1),
                  onSubmitted: (raw) {
                    final parsed = int.tryParse(raw);
                    if (parsed != null && parsed >= 0) {
                      onRepsChanged(parsed.clamp(0, 999));
                    }
                  },
                ),
              ),
              if (effortMode != 'off') ...<Widget>[
                const SizedBox(width: 8),
                SizedBox(
                  width: 44,
                  child: PopupMenuButton<int>(
                    tooltip: effortMode.toUpperCase(),
                    onSelected: onEffortChanged,
                    itemBuilder: (_) => effortMode == 'rir'
                        ? List<PopupMenuEntry<int>>.generate(
                            6,
                            (v) => PopupMenuItem<int>(
                              value: v,
                              child: Text('$v RIR'),
                            ),
                          )
                        : List<PopupMenuEntry<int>>.generate(5, (i) {
                            final v = 6 + i;
                            return PopupMenuItem<int>(
                              value: v,
                              child: Text('RPE $v'),
                            );
                          }),
                    child: Container(
                      height: 38,
                      alignment: Alignment.center,
                      decoration: BoxDecoration(
                        color: colorScheme.surfaceContainerHighest,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        effortMode == 'rir'
                            ? (set.rir?.toString() ?? '—')
                            : (set.rpe != null
                                  ? set.rpe!.toInt().toString()
                                  : '—'),
                        style: theme.textTheme.labelLarge,
                      ),
                    ),
                  ),
                ),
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
        ],
      ),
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
