part of 'open_gym_dashboard_screen.dart';

class _PlanTab extends StatefulWidget {
  const _PlanTab({required this.controller, required this.onOpenMuscleVolume});

  final OpenGymController controller;
  final VoidCallback onOpenMuscleVolume;

  @override
  State<_PlanTab> createState() => _PlanTabState();
}

class _PlanTabState extends State<_PlanTab> {
  bool _showRoutines = false;
  bool _editingLoop = false;
  bool _editingRoutines = false;

  static const List<String> _weekdayNames = <String>[
    'Monday',
    'Tuesday',
    'Wednesday',
    'Thursday',
    'Friday',
    'Saturday',
    'Sunday',
  ];

  static const List<String> _weekdayShort = <String>[
    'Mo',
    'Tu',
    'We',
    'Th',
    'Fr',
    'Sa',
    'Su',
  ];

  void _openRoutineEditor(WorkoutTemplate template) {
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => RoutineBuilderScreen(
          controller: widget.controller,
          existingTemplate: template,
        ),
      ),
    );
  }

  Future<void> _createAndOpenNewRoutine() async {
    final created = await widget.controller.createNewRoutine();
    if (mounted) {
      _openRoutineEditor(created);
    }
  }

  Future<void> _deleteRoutineWithUndo(WorkoutTemplate template) async {
    final snapshot = await widget.controller.deleteTemplateWithSnapshot(
      template.id,
    );
    if (snapshot == null || !mounted) return;
    showOpenGymUndoToast(
      context,
      message: '“${template.name}” gone.',
      onUndo: () => widget.controller.restoreTemplateSnapshot(snapshot),
    );
  }

  Future<void> _duplicateRoutineWithUndo(WorkoutTemplate template) async {
    final copy = await widget.controller.duplicateTemplate(
      template.id,
      insertBelowOriginal: true,
    );
    if (!mounted || copy == null) return;
    showOpenGymUndoToast(
      context,
      message: 'Copied as “${copy.name}”.',
      onUndo: () => widget.controller.deleteTemplate(copy.id),
    );
  }

  Future<void> _removeStopFromLoopWithUndo(int index, String stopName) async {
    final snap = await widget.controller.removeStopFromRotation(index);
    if (!mounted) return;
    showOpenGymUndoToast(
      context,
      message: '“$stopName” is out of the loop.',
      onUndo: () => widget.controller.restoreRotationSnapshot(snap),
    );
  }

  Future<void> _switchTrainingMode(String nextMode) async {
    final current = widget.controller.preferences.trainingMode;
    if (nextMode == current) return;

    if (nextMode == 'fixed_week' &&
        widget.controller.rotationSequence.isNotEmpty) {
      final confirmed = await showBackToFixedWeekDialog(context);
      if (!confirmed) return;
    }

    await widget.controller.savePreferences(
      widget.controller.preferences.copyWith(trainingMode: nextMode),
    );
  }

  String _routineSubtitle(WorkoutTemplate t) {
    final parts = <String>['${t.entries.length} exercises'];
    final days = widget.controller.assignedWeekdaysForTemplate(t.id);
    if (days.isNotEmpty) {
      parts.add(days.map((d) => _weekdayShort[(d - 1).clamp(0, 6)]).join(', '));
    }
    return parts.join(' · ');
  }

  Widget _buildRoutineRow(WorkoutTemplate t) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final partsMap = <String, int>{for (final e in t.entries) e.bodyPart: 4};

    final card = Card(
      margin: const EdgeInsets.only(bottom: 10),
      child: ListTile(
        leading: RoutineGlyphBadge(iconKey: t.iconKey),
        title: Row(
          children: <Widget>[
            if (t.isFavorite) ...<Widget>[
              Icon(Icons.star_rounded, size: 16, color: colorScheme.primary),
              const SizedBox(width: 4),
            ],
            Expanded(child: Text(t.name, overflow: TextOverflow.ellipsis)),
          ],
        ),
        subtitle: Text(_routineSubtitle(t)),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            if (t.entries.isNotEmpty)
              BodyMapWidget(weeklySetsByBodyPart: partsMap, compact: true),
            const Icon(Icons.chevron_right),
          ],
        ),
        onTap: () => _openRoutineEditor(t),
      ),
    );

    if (!widget.controller.preferences.swipeActionsEnabled) return card;

    return Dismissible(
      key: ValueKey<String>('routine_${t.id}'),
      background: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: Alignment.centerLeft,
        decoration: BoxDecoration(
          color: colorScheme.primary,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          children: <Widget>[
            Icon(Icons.copy_rounded, color: colorScheme.onPrimary),
            const SizedBox(width: 8),
            Text(
              'Duplicate',
              style: TextStyle(
                color: colorScheme.onPrimary,
                fontWeight: FontWeight.w700,
              ),
            ),
          ],
        ),
      ),
      secondaryBackground: Container(
        margin: const EdgeInsets.only(bottom: 10),
        padding: const EdgeInsets.symmetric(horizontal: 18),
        alignment: Alignment.centerRight,
        decoration: BoxDecoration(
          color: colorScheme.error,
          borderRadius: BorderRadius.circular(12),
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: <Widget>[
            Text(
              'Delete',
              style: TextStyle(
                color: colorScheme.onError,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(width: 8),
            Icon(Icons.delete_outline, color: colorScheme.onError),
          ],
        ),
      ),
      confirmDismiss: (direction) async {
        if (direction == DismissDirection.startToEnd) {
          await _duplicateRoutineWithUndo(t);
        } else {
          await _deleteRoutineWithUndo(t);
        }
        return false;
      },
      child: card,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final templates = widget.controller.templates;
    final mode = widget.controller.preferences.trainingMode;
    final isConnected =
        widget.controller.serverConnection?.isConnected ?? false;

    final seq = widget.controller.rotationSequence;
    final nextLoopIdx = widget.controller.nextRotationStopIndex;
    final completedLoopSet = widget
        .controller
        .preferences
        .rotationCompletedIndices
        .toSet();
    final byId = <String, WorkoutTemplate>{for (final t in templates) t.id: t};

    // Group routines for non-edit Routines tab (Favourites, unfoldered, folders).
    final favTemplates = templates.where((t) => t.isFavorite).toList();
    final nonFavTemplates = templates.where((t) => !t.isFavorite).toList();
    final unfoldered = nonFavTemplates
        .where((t) => t.folder == null || t.folder!.trim().isEmpty)
        .toList();
    final folderMap = <String, List<WorkoutTemplate>>{};
    for (final t in nonFavTemplates) {
      final f = t.folder?.trim();
      if (f != null && f.isNotEmpty) {
        folderMap.putIfAbsent(f, () => <WorkoutTemplate>[]).add(t);
      }
    }

    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        12,
        16,
        32 + MediaQuery.paddingOf(context).bottom,
      ),
      children: <Widget>[
        Row(
          children: <Widget>[
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    'Plan',
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  Text(
                    mode == 'fixed_week'
                        ? 'Your weekly routine'
                        : 'Your routines in a loop',
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
            if (isConnected) ...<Widget>[
              IconButton.filledTonal(
                tooltip: 'Community routines',
                icon: const Icon(Icons.public_outlined),
                onPressed: () => Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) =>
                        CommunityRoutinesScreen(controller: widget.controller),
                  ),
                ),
              ),
              const SizedBox(width: 6),
            ],
            IconButton.filledTonal(
              tooltip: 'Plan options',
              icon: const Icon(Icons.ios_share_rounded),
              onPressed: () => showPlanOptionsSheet(
                context,
                controller: widget.controller,
                onOpenRoutine: _openRoutineEditor,
              ),
            ),
          ],
        ),
        const SizedBox(height: 12),
        SizedBox(
          width: double.infinity,
          child: SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: const <ButtonSegment<bool>>[
              ButtonSegment<bool>(value: false, label: Text('Schedule')),
              ButtonSegment<bool>(value: true, label: Text('Routines')),
            ],
            selected: <bool>{_showRoutines},
            onSelectionChanged: (s) => setState(() => _showRoutines = s.first),
          ),
        ),
        const SizedBox(height: 16),
        if (!_showRoutines) ...<Widget>[
          Card(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Row(
                    children: <Widget>[
                      Container(
                        width: 34,
                        height: 34,
                        decoration: BoxDecoration(
                          color: colorScheme.primaryContainer,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Icon(
                          Icons.repeat_rounded,
                          size: 20,
                          color: colorScheme.onPrimaryContainer,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text('How you train', style: theme.textTheme.titleMedium),
                    ],
                  ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: SegmentedButton<String>(
                      showSelectedIcon: false,
                      segments: const <ButtonSegment<String>>[
                        ButtonSegment<String>(
                          value: 'fixed_week',
                          label: Text('Fixed Week'),
                        ),
                        ButtonSegment<String>(
                          value: 'rotation',
                          label: Text('Rotation'),
                        ),
                      ],
                      selected: <String>{mode},
                      onSelectionChanged: (s) => _switchTrainingMode(s.first),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            mode == 'rotation'
                ? 'Routines in a loop. Whatever is next stays next until you train it, whatever the day.'
                : 'The same routines on the same weekdays, every week.',
            style: theme.textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 16),
          if (mode == 'fixed_week') ...<Widget>[
            Text('This week', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: List<Widget>.generate(7, (i) {
                  final weekday = i + 1;
                  final dayRoutines = widget.controller.routinesForWeekday(
                    weekday,
                  );
                  final isRest = dayRoutines.isEmpty;
                  final partsMap = <String, int>{
                    for (final r in dayRoutines)
                      for (final e in r.entries) e.bodyPart: 4,
                  };
                  return Column(
                    children: <Widget>[
                      if (i > 0) const Divider(height: 1),
                      ListTile(
                        leading: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            SizedBox(
                              width: 30,
                              child: Text(
                                _weekdayShort[i],
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: weekday == DateTime.now().weekday
                                      ? colorScheme.primary
                                      : colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            RoutineGlyphBadge(
                              iconKey: isRest
                                  ? 'moon'
                                  : dayRoutines.first.iconKey,
                              isRestDay: isRest,
                              size: 36,
                            ),
                          ],
                        ),
                        title: Text(
                          isRest
                              ? 'Rest day'
                              : dayRoutines.map((r) => r.name).join(' + '),
                        ),
                        subtitle: Text(
                          isRest
                              ? 'Tap to plan something'
                              : dayRoutines.length == 1
                              ? '${dayRoutines.first.entries.length} exercises'
                              : '${dayRoutines.length} routines',
                        ),
                        trailing: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            if (!isRest && partsMap.isNotEmpty)
                              BodyMapWidget(
                                weeklySetsByBodyPart: partsMap,
                                compact: true,
                              ),
                            const Icon(Icons.chevron_right),
                          ],
                        ),
                        onTap: () => showDayAssignSheet(
                          context,
                          controller: widget.controller,
                          weekday: weekday,
                          weekdayName: _weekdayNames[i],
                        ),
                      ),
                    ],
                  );
                }),
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Want two routines on one day? Tap the day and pick both.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            Card(
              child: Column(
                children: <Widget>[
                  ListTile(
                    leading: const Icon(Icons.calendar_month_outlined),
                    title: const Text('Programmes'),
                    subtitle: const Text(
                      'Run a multi-week block with %1RM or RPE targets',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => Navigator.of(context).push<void>(
                      MaterialPageRoute<void>(
                        builder: (_) =>
                            ProgrammesScreen(controller: widget.controller),
                      ),
                    ),
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: const Icon(Icons.assignment_outlined),
                    title: const Text('Load a starter plan'),
                    subtitle: const Text('PPL, Upper / Lower, 5×5, Bodyweight'),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => showStarterPlanSheet(
                      context,
                      controller: widget.controller,
                    ),
                  ),
                ],
              ),
            ),
          ] else ...<Widget>[
            Row(
              children: <Widget>[
                Text('The loop', style: theme.textTheme.titleMedium),
                const Spacer(),
                if (seq.isNotEmpty)
                  TextButton(
                    onPressed: () =>
                        setState(() => _editingLoop = !_editingLoop),
                    child: Text(_editingLoop ? 'Done' : 'Edit'),
                  ),
                const SizedBox(width: 4),
                FilledButton.tonalIcon(
                  onPressed: templates.isEmpty
                      ? null
                      : () => showAddToRotationSheet(
                          context,
                          controller: widget.controller,
                        ),
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Add'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (seq.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(20),
                  child: Text(
                    'No rotation yet. Tap + Add to add routines or rest days in the order you want to train them.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else if (_editingLoop)
              ReorderableListView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                buildDefaultDragHandles: false,
                itemCount: seq.length,
                onReorderItem: (oldIndex, newIndex) => widget.controller
                    .reorderRotation(oldIndex, newIndex, preAdjusted: true),
                itemBuilder: (context, idx) {
                  final id = seq[idx];
                  final isRest = id == OpenGymController.restStopId;
                  final t = isRest ? null : byId[id];
                  final stopName = isRest ? 'Rest day' : (t?.name ?? 'Routine');
                  final isNext = idx == nextLoopIdx;

                  return Card(
                    key: ValueKey<String>('edit_loop_${idx}_$id'),
                    margin: const EdgeInsets.only(bottom: 10),
                    child: ListTile(
                      leading: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          IconButton(
                            icon: Icon(
                              Icons.remove_circle,
                              color: colorScheme.error,
                            ),
                            tooltip: 'Remove from loop',
                            onPressed: () =>
                                _removeStopFromLoopWithUndo(idx, stopName),
                          ),
                          CircleAvatar(
                            radius: 14,
                            backgroundColor: isNext
                                ? colorScheme.primary
                                : colorScheme.surfaceContainerHighest,
                            foregroundColor: isNext
                                ? colorScheme.onPrimary
                                : colorScheme.onSurfaceVariant,
                            child: Text(
                              '${idx + 1}',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          RoutineGlyphBadge(
                            iconKey: isRest
                                ? 'moon'
                                : (t?.iconKey ?? 'barbell'),
                            isRestDay: isRest,
                            size: 38,
                          ),
                        ],
                      ),
                      title: Text(stopName),
                      subtitle: Text(
                        isRest
                            ? 'A day off before the next one'
                            : isNext
                            ? 'Up next'
                            : '${t?.entries.length ?? 0} exercises',
                      ),
                      trailing: ReorderableDragStartListener(
                        index: idx,
                        child: const Icon(Icons.unfold_more_rounded),
                      ),
                    ),
                  );
                },
              )
            else
              ...seq.asMap().entries.map((entry) {
                final idx = entry.key;
                final id = entry.value;
                final isRest = id == OpenGymController.restStopId;
                final t = isRest ? null : byId[id];
                final stopName = isRest ? 'Rest day' : (t?.name ?? 'Routine');
                final isDone = !isRest && completedLoopSet.contains(idx);
                final isNext = idx == nextLoopIdx;
                final partsMap = <String, int>{
                  if (t != null)
                    for (final e in t.entries) e.bodyPart: 4,
                };

                final card = Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        CircleAvatar(
                          radius: 15,
                          backgroundColor: isNext || isDone
                              ? colorScheme.primary
                              : colorScheme.surfaceContainerHighest,
                          foregroundColor: isNext || isDone
                              ? colorScheme.onPrimary
                              : colorScheme.onSurfaceVariant,
                          child: isDone
                              ? const Icon(Icons.check, size: 16)
                              : Text(
                                  '${idx + 1}',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                        ),
                        const SizedBox(width: 10),
                        RoutineGlyphBadge(
                          iconKey: isRest ? 'moon' : (t?.iconKey ?? 'barbell'),
                          isRestDay: isRest,
                        ),
                      ],
                    ),
                    title: Text(stopName),
                    subtitle: Text(
                      isRest
                          ? 'A day off before the next one'
                          : isDone
                          ? 'Done'
                          : isNext
                          ? 'Up next'
                          : '${t?.entries.length ?? 0} exercises',
                    ),
                    trailing: (!isRest && t != null && t.entries.isNotEmpty)
                        ? BodyMapWidget(
                            weeklySetsByBodyPart: partsMap,
                            compact: true,
                          )
                        : null,
                  ),
                );

                if (!widget.controller.preferences.swipeActionsEnabled) {
                  return card;
                }

                return Dismissible(
                  key: ValueKey<String>('loop_${idx}_$id'),
                  direction: DismissDirection.endToStart,
                  background: const SizedBox.shrink(),
                  secondaryBackground: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.symmetric(horizontal: 18),
                    alignment: Alignment.centerRight,
                    decoration: BoxDecoration(
                      color: colorScheme.error,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: <Widget>[
                        Icon(Icons.remove, color: colorScheme.onError),
                        Text(
                          'Remove',
                          style: TextStyle(
                            color: colorScheme.onError,
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  confirmDismiss: (_) async {
                    await _removeStopFromLoopWithUndo(idx, stopName);
                    return false;
                  },
                  child: card,
                );
              }),
            if (seq.isNotEmpty) ...<Widget>[
              Text(
                '${widget.controller.completedInCurrentRound} of ${widget.controller.totalRoutinesInLoop} done this round. '
                '${_editingLoop ? 'Drag to reorder. Tap the minus to take one out.' : 'Trained out of order? Just pick another routine on Home.'}',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Align(
                alignment: Alignment.centerLeft,
                child: TextButton.icon(
                  onPressed: () => widget.controller.resetRotation(),
                  icon: const Icon(Icons.refresh, size: 18),
                  label: const Text('Start the loop over'),
                ),
              ),
            ],
            const SizedBox(height: 16),
            Text('Also on fixed days', style: theme.textTheme.titleMedium),
            const SizedBox(height: 4),
            Text(
              'Pin a routine to a specific weekday alongside your rotation.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Card(
              child: Column(
                children: List<Widget>.generate(7, (i) {
                  final weekday = i + 1;
                  final dayRoutines = widget.controller.routinesForWeekday(
                    weekday,
                  );
                  final isRest = dayRoutines.isEmpty;
                  return Column(
                    children: <Widget>[
                      if (i > 0) const Divider(height: 1),
                      ListTile(
                        dense: true,
                        leading: SizedBox(
                          width: 30,
                          child: Text(
                            _weekdayShort[i],
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: weekday == DateTime.now().weekday
                                  ? colorScheme.primary
                                  : colorScheme.onSurfaceVariant,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        title: Text(
                          isRest
                              ? 'Flexible (from loop)'
                              : dayRoutines.map((r) => r.name).join(' + '),
                          style: isRest
                              ? theme.textTheme.bodyMedium?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                )
                              : null,
                        ),
                        trailing: const Icon(Icons.chevron_right, size: 18),
                        onTap: () => showDayAssignSheet(
                          context,
                          controller: widget.controller,
                          weekday: weekday,
                          weekdayName: _weekdayNames[i],
                        ),
                      ),
                    ],
                  );
                }),
              ),
            ),
          ],
          if (templates.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: <Widget>[
                  ListTile(
                    leading: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: colorScheme.secondaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.bar_chart_rounded,
                        color: colorScheme.onSecondaryContainer,
                        size: 20,
                      ),
                    ),
                    title: const Text('Weekly muscle volume'),
                    subtitle: const Text(
                      'See planned vs. completed sets in Stats',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: widget.onOpenMuscleVolume,
                  ),
                  const Divider(height: 1),
                  ListTile(
                    leading: Container(
                      width: 34,
                      height: 34,
                      decoration: BoxDecoration(
                        color: colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(
                        Icons.tune_rounded,
                        color: colorScheme.onPrimaryContainer,
                        size: 20,
                      ),
                    ),
                    title: const Text('Weekly sets per muscle'),
                    subtitle: const Text(
                      'Customize MEV–MRV target ranges for 13 muscles',
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: () => showWeeklyMuscleRangesSheet(
                      context,
                      controller: widget.controller,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ] else ...<Widget>[
          Row(
            children: <Widget>[
              if (templates.isNotEmpty)
                TextButton(
                  onPressed: () =>
                      setState(() => _editingRoutines = !_editingRoutines),
                  child: Text(_editingRoutines ? 'Done' : 'Edit'),
                ),
              const Spacer(),
              FilledButton.tonalIcon(
                onPressed: _createAndOpenNewRoutine,
                icon: const Icon(Icons.add, size: 18),
                label: const Text('New routine'),
              ),
            ],
          ),
          const SizedBox(height: 10),
          if (templates.isEmpty)
            Card(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Column(
                  children: <Widget>[
                    Icon(
                      Icons.assignment_outlined,
                      size: 36,
                      color: colorScheme.onSurfaceVariant,
                    ),
                    const SizedBox(height: 8),
                    const Text('No routines yet.'),
                    const SizedBox(height: 10),
                    FilledButton.tonalIcon(
                      onPressed: () => showStarterPlanSheet(
                        context,
                        controller: widget.controller,
                      ),
                      icon: const Icon(Icons.assignment_outlined),
                      label: const Text('Load starter plan'),
                    ),
                  ],
                ),
              ),
            )
          else if (_editingRoutines) ...<Widget>[
            ReorderableListView.builder(
              shrinkWrap: true,
              physics: const NeverScrollableScrollPhysics(),
              buildDefaultDragHandles: false,
              itemCount: templates.length,
              onReorderItem: (oldIndex, newIndex) => widget.controller
                  .reorderTemplates(oldIndex, newIndex, preAdjusted: true),
              itemBuilder: (context, idx) {
                final t = templates[idx];
                return Card(
                  key: ValueKey<String>('edit_routine_${t.id}'),
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ListTile(
                    leading: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        IconButton(
                          icon: Icon(
                            Icons.remove_circle,
                            color: colorScheme.error,
                          ),
                          tooltip: 'Delete routine',
                          onPressed: () => _deleteRoutineWithUndo(t),
                        ),
                        RoutineGlyphBadge(iconKey: t.iconKey),
                      ],
                    ),
                    title: Text(t.name),
                    subtitle: Text(_routineSubtitle(t)),
                    trailing: templates.length > 1
                        ? ReorderableDragStartListener(
                            index: idx,
                            child: const Icon(Icons.unfold_more_rounded),
                          )
                        : null,
                  ),
                );
              },
            ),
            const SizedBox(height: 4),
            Text(
              'Drag to reorder. Tap the minus to delete.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ] else ...<Widget>[
            if (favTemplates.isNotEmpty) ...<Widget>[
              Row(
                children: <Widget>[
                  Icon(
                    Icons.star_rounded,
                    size: 16,
                    color: colorScheme.primary,
                  ),
                  const SizedBox(width: 6),
                  Text(
                    'Favourites',
                    style: theme.textTheme.titleSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              ...favTemplates.map(_buildRoutineRow),
              const SizedBox(height: 8),
            ],
            ...unfoldered.map(_buildRoutineRow),
            for (final entry in folderMap.entries) ...<Widget>[
              const SizedBox(height: 6),
              Builder(
                builder: (context) {
                  final folderName = entry.key;
                  final folderRoutines = entry.value;
                  final isOpen = widget.controller.isFolderOpen(folderName);
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      InkWell(
                        borderRadius: BorderRadius.circular(10),
                        onTap: () => widget.controller.setFolderOpen(
                          folderName,
                          !isOpen,
                        ),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 8,
                          ),
                          child: Row(
                            children: <Widget>[
                              const Icon(Icons.folder_outlined, size: 18),
                              const SizedBox(width: 8),
                              Expanded(
                                child: Text(
                                  folderName,
                                  style: theme.textTheme.titleSmall,
                                ),
                              ),
                              Text(
                                '${folderRoutines.length}',
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(width: 4),
                              Icon(
                                isOpen
                                    ? Icons.keyboard_arrow_down
                                    : Icons.chevron_right,
                                size: 18,
                              ),
                            ],
                          ),
                        ),
                      ),
                      if (isOpen) ...folderRoutines.map(_buildRoutineRow),
                    ],
                  );
                },
              ),
            ],
            const SizedBox(height: 4),
            Text(
              'Tap a routine to edit it. Reorder and delete are behind Edit.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: colorScheme.onSurfaceVariant,
              ),
            ),
          ],
        ],
      ],
    );
  }
}
