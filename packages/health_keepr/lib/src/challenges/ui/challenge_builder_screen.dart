import 'dart:async';

import 'package:flutter/material.dart';

import '../../contracts/health_data_store.dart';
import '../../contracts/health_record_metadata.dart';
import '../models/challenge_goal_block.dart';
import '../models/challenge_goal_def.dart';
import '../models/challenge_run.dart';
import '../models/challenge_template.dart';
import '../storage/challenge_repository.dart';
import 'challenge_block_editor_sheet.dart';

/// Internal mutable item on the builder canvas.
class _CanvasBlockItem {
  _CanvasBlockItem({
    required this.keyId,
    required this.block,
    this.existingGoalDef,
  });

  final String keyId;
  ChallengeGoalBlock block;

  /// Non-null when editing an existing goal on an active [ChallengeRun].
  final ChallengeGoalDef? existingGoalDef;

  bool get isSameRuleAsExisting {
    final prev = existingGoalDef;
    if (prev == null) return false;
    return prev.label == block.label &&
        prev.category == block.category &&
        prev.type == block.type &&
        prev.targetValue == block.targetValue &&
        prev.isUpperBound == block.isUpperBound &&
        prev.unit == block.unit &&
        prev.cadence == block.cadence &&
        prev.autofillSource == block.autofillSource;
  }
}

enum _LibraryFilter { all, builtIn, custom }

/// Drag-and-drop Challenge Builder & Editor supporting both reusable
/// [ChallengeTemplate] blueprints and active [ChallengeRun] editing.
///
/// - Drag blocks from the bottom Block Library palette onto the canvas (or tap
///   to append).
/// - Drag existing canvas items by handle to reorder (`ReorderableListView`).
/// - Tap any canvas block to edit its target, cadence, auto-fill, or reminder
///   times.
/// - On active runs:
///   - `sortOrder` and `reminderTimes` update in-place (no version bump).
///   - Target/rule changes use append-only `replaceGoalVersion(...)` from
///     [todayKey].
///   - Removals archive from [todayKey] without mutating past daily logs.
class ChallengeBuilderScreen extends StatefulWidget {
  const ChallengeBuilderScreen({
    super.key,
    required this.store,
    this.template,
    this.activeRun,
    this.clock,
  }) : assert(
         template == null || activeRun == null,
         'Pass either template or activeRun, not both',
       );

  final HealthDataStore store;
  final ChallengeTemplate? template;
  final ChallengeRun? activeRun;
  final DateTime Function()? clock;

  bool get isEditingRun => activeRun != null;

  @override
  State<ChallengeBuilderScreen> createState() => _ChallengeBuilderScreenState();
}

class _ChallengeBuilderScreenState extends State<ChallengeBuilderScreen> {
  late final ChallengeRepository _repo = ChallengeRepository(widget.store);
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _durationController;

  bool _loading = true;
  bool _saving = false;
  bool _isDragHovering = false;
  _LibraryFilter _libraryFilter = _LibraryFilter.all;

  List<_CanvasBlockItem> _canvasItems = <_CanvasBlockItem>[];
  final List<ChallengeGoalDef> _removedRunGoals = <ChallengeGoalDef>[];
  List<ChallengeGoalBlock> _customBlocks = <ChallengeGoalBlock>[];
  final List<ChallengeGoalBlock> _builtInBlocks =
      ChallengeGoalBlock.builtInPresets();

  String get _todayKey =>
      formatChallengeDateKey((widget.clock ?? DateTime.now)());

  @override
  void initState() {
    super.initState();
    final run = widget.activeRun;
    final tpl = widget.template;
    _titleController = TextEditingController(
      text: run?.title ?? tpl?.title ?? 'My Custom Challenge',
    );
    _descriptionController = TextEditingController(
      text: tpl?.description ?? '',
    );
    _durationController = TextEditingController(
      text: (run?.durationDays ?? tpl?.durationDays ?? 75).toString(),
    );
    unawaited(_loadData());
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _durationController.dispose();
    super.dispose();
  }

  Future<void> _loadData() async {
    final customBlocks = await _repo.loadCustomBlocks();
    final items = <_CanvasBlockItem>[];
    final run = widget.activeRun;
    final tpl = widget.template;

    if (run != null) {
      final defs = await _repo.loadGoalDefs(run.id);
      final activeDefs = defs.where((d) => d.isActiveOn(_todayKey)).toList()
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      for (final def in activeDefs) {
        items.add(
          _CanvasBlockItem(
            keyId: def.id,
            existingGoalDef: def,
            block: ChallengeGoalBlock(
              id: def.id,
              label: def.label,
              category: def.category,
              type: def.type,
              targetValue: def.targetValue,
              isUpperBound: def.isUpperBound,
              unit: def.unit,
              cadence: def.cadence,
              autofillSource: def.autofillSource,
              reminderTimes: def.reminderTimes,
              updatedAt: def.updatedAt,
            ),
          ),
        );
      }
    } else if (tpl != null) {
      final specs = List<ChallengeGoalSpec>.from(tpl.defaultGoalSpecs)
        ..sort((a, b) => a.sortOrder.compareTo(b.sortOrder));
      for (final spec in specs) {
        items.add(
          _CanvasBlockItem(
            keyId: HealthRecordMetadata.generateId(),
            block: ChallengeGoalBlock(
              id: HealthRecordMetadata.generateId(),
              label: spec.label,
              category: spec.category,
              type: spec.type,
              targetValue: spec.targetValue,
              isUpperBound: spec.isUpperBound,
              unit: spec.unit,
              cadence: spec.cadence,
              autofillSource: spec.autofillSource,
              reminderTimes: spec.reminderTimes,
              updatedAt: HealthRecordMetadata.nowUtcIso(),
            ),
          ),
        );
      }
    }

    if (!mounted) return;
    setState(() {
      _customBlocks = customBlocks;
      _canvasItems = items;
      _loading = false;
    });
  }

  void _addBlockToCanvas(ChallengeGoalBlock block) {
    setState(() {
      _canvasItems.add(
        _CanvasBlockItem(
          keyId: HealthRecordMetadata.generateId(),
          block: block.copyWith(
            id: HealthRecordMetadata.generateId(),
            isBuiltIn: false,
          ),
        ),
      );
    });
  }

  Future<void> _createCustomBlock() async {
    final result = await ChallengeBlockEditorSheet.show(
      context,
      showSaveToLibraryToggle: true,
      defaultSaveToLibrary: true,
    );
    if (result == null) return;
    if (result.saveToLibrary) {
      await _repo.saveCustomBlock(result.block);
      final refreshed = await _repo.loadCustomBlocks();
      if (mounted) setState(() => _customBlocks = refreshed);
    }
    _addBlockToCanvas(result.block);
  }

  Future<void> _editCanvasItem(_CanvasBlockItem item) async {
    final result = await ChallengeBlockEditorSheet.show(
      context,
      initialBlock: item.block,
      showSaveToLibraryToggle: true,
      defaultSaveToLibrary: false,
    );
    if (result == null) return;
    if (result.saveToLibrary) {
      await _repo.saveCustomBlock(
        result.block.copyWith(id: HealthRecordMetadata.generateId()),
      );
      final refreshed = await _repo.loadCustomBlocks();
      if (mounted) setState(() => _customBlocks = refreshed);
    }
    setState(() => item.block = result.block);
  }

  void _removeCanvasItem(int index) {
    setState(() {
      final removed = _canvasItems.removeAt(index);
      if (removed.existingGoalDef != null) {
        _removedRunGoals.add(removed.existingGoalDef!);
      }
    });
  }

  Future<void> _deleteCustomBlock(ChallengeGoalBlock block) async {
    await _repo.deleteCustomBlock(block.id);
    final refreshed = await _repo.loadCustomBlocks();
    if (!mounted) return;
    setState(() => _customBlocks = refreshed);
  }

  Future<void> _save({bool startRunFromTemplate = false}) async {
    final title = _titleController.text.trim();
    if (title.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please enter a challenge title.')),
      );
      return;
    }
    final duration = int.tryParse(_durationController.text.trim()) ?? 75;
    if (duration <= 0 || duration > 365) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Duration must be between 1 and 365 days.'),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final run = widget.activeRun;
      if (run != null) {
        await _repo.saveRun(run.copyWith(title: title, durationDays: duration));
        for (final removed in _removedRunGoals) {
          await _repo.archiveGoal(removed, archivedFromDateKey: _todayKey);
        }
        for (var i = 0; i < _canvasItems.length; i++) {
          final item = _canvasItems[i];
          final existing = item.existingGoalDef;
          if (existing == null) {
            await _repo.saveGoalDef(
              item.block.toGoalDef(
                runId: run.id,
                effectiveFrom: _todayKey,
                sortOrder: i,
              ),
            );
          } else if (item.isSameRuleAsExisting) {
            // Only sortOrder and/or reminderTimes changed -> update in-place.
            await _repo.saveGoalDef(
              existing.copyWith(
                sortOrder: i,
                reminderTimes: item.block.reminderTimes,
              ),
            );
          } else {
            // Rule/target changed -> append-only new version from today.
            final next = await _repo.replaceGoalVersion(
              previous: existing,
              effectiveFromDateKey: _todayKey,
              label: item.block.label,
              category: item.block.category,
              type: item.block.type,
              targetValue: item.block.targetValue,
              isUpperBound: item.block.isUpperBound,
              unit: item.block.unit,
              cadence: item.block.cadence,
              autofillSource: item.block.autofillSource,
            );
            await _repo.saveGoalDef(
              next.copyWith(
                sortOrder: i,
                reminderTimes: item.block.reminderTimes,
              ),
            );
          }
        }
        if (!mounted) return;
        Navigator.of(context).pop(run.id);
      } else {
        final specs = <ChallengeGoalSpec>[
          for (var i = 0; i < _canvasItems.length; i++)
            _canvasItems[i].block.toGoalSpec(sortOrder: i),
        ];
        final tpl = ChallengeTemplate(
          id: widget.template?.id ?? HealthRecordMetadata.generateId(),
          title: title,
          description: _descriptionController.text.trim(),
          durationDays: duration,
          defaultGoalSpecs: specs,
          updatedAt: HealthRecordMetadata.nowUtcIso(),
        );
        await _repo.saveTemplate(tpl);
        String? createdRunId;
        if (startRunFromTemplate) {
          final spawned = await _repo.createRunFromTemplate(
            tpl,
            title: title,
            startDate: _todayKey,
          );
          createdRunId = spawned.id;
        }
        if (!mounted) return;
        Navigator.of(context).pop(createdRunId ?? tpl.id);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  List<ChallengeGoalBlock> get _filteredLibraryBlocks {
    return switch (_libraryFilter) {
      _LibraryFilter.all => <ChallengeGoalBlock>[
        ..._customBlocks,
        ..._builtInBlocks,
      ],
      _LibraryFilter.builtIn => _builtInBlocks,
      _LibraryFilter.custom => _customBlocks,
    };
  }

  String _blockSubtitle(ChallengeGoalBlock block) {
    final parts = <String>[block.category];
    if (block.type == ChallengeGoalType.numeric && block.targetValue != null) {
      final val = block.targetValue! == block.targetValue!.roundToDouble()
          ? block.targetValue!.round().toString()
          : block.targetValue!.toStringAsFixed(1);
      final cmp = block.isUpperBound ? '≤' : '≥';
      parts.add('$cmp $val ${block.unit ?? ''}'.trim());
    } else if (block.type == ChallengeGoalType.note) {
      parts.add('1-line note');
    }
    if (block.cadence == ChallengeGoalCadence.gymDay) {
      parts.add('Gym Day');
    } else if (block.cadence == ChallengeGoalCadence.restDay) {
      parts.add('Rest Day');
    }
    if (block.reminderTimes.isNotEmpty) {
      parts.add('🔔 ${block.reminderTimes.join(', ')}');
    }
    return parts.join(' · ');
  }

  IconData _iconForBlock(ChallengeGoalBlock block) {
    return switch (block.type) {
      ChallengeGoalType.boolean => Icons.check_box_outlined,
      ChallengeGoalType.numeric => Icons.analytics_outlined,
      ChallengeGoalType.note => Icons.edit_note_outlined,
    };
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: Text(
          widget.isEditingRun ? 'Edit Run Blocks' : 'Challenge Builder',
        ),
        actions: <Widget>[
          if (!widget.isEditingRun)
            TextButton(
              onPressed: _saving
                  ? null
                  : () => _save(startRunFromTemplate: true),
              child: const Text('Save & start'),
            ),
          FilledButton.tonal(
            onPressed: _saving ? null : () => _save(),
            child: _saving
                ? const SizedBox(
                    width: 16,
                    height: 16,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('Save'),
          ),
          const SizedBox(width: 8),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : Column(
              children: <Widget>[
                _buildMetadataHeader(theme),
                Expanded(child: _buildDropCanvas(theme, colorScheme)),
                _buildBlockLibraryPalette(theme, colorScheme),
              ],
            ),
    );
  }

  Widget _buildMetadataHeader(ThemeData theme) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
      child: Column(
        children: <Widget>[
          Row(
            children: <Widget>[
              Expanded(
                flex: 3,
                child: TextField(
                  controller: _titleController,
                  decoration: const InputDecoration(
                    labelText: 'Challenge title',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  textCapitalization: TextCapitalization.sentences,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: TextField(
                  controller: _durationController,
                  keyboardType: TextInputType.number,
                  decoration: const InputDecoration(
                    labelText: 'Days',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
            ],
          ),
          if (!widget.isEditingRun) ...<Widget>[
            const SizedBox(height: 8),
            TextField(
              controller: _descriptionController,
              decoration: const InputDecoration(
                labelText: 'Description (optional)',
                border: OutlineInputBorder(),
                isDense: true,
              ),
              textCapitalization: TextCapitalization.sentences,
            ),
          ] else
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text(
                'Changes apply from $_todayKey. Past days stay unchanged.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildDropCanvas(ThemeData theme, ColorScheme colorScheme) {
    return DragTarget<ChallengeGoalBlock>(
      onWillAcceptWithDetails: (_) {
        if (!_isDragHovering) setState(() => _isDragHovering = true);
        return true;
      },
      onLeave: (_) {
        if (_isDragHovering) setState(() => _isDragHovering = false);
      },
      onAcceptWithDetails: (details) {
        setState(() => _isDragHovering = false);
        _addBlockToCanvas(details.data);
      },
      builder: (context, candidateData, rejectedData) {
        return AnimatedContainer(
          duration: const Duration(milliseconds: 160),
          margin: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: _isDragHovering
                  ? colorScheme.primary
                  : colorScheme.outlineVariant,
              width: _isDragHovering ? 2 : 1,
            ),
            color: _isDragHovering
                ? colorScheme.primaryContainer.withValues(alpha: 0.25)
                : colorScheme.surfaceContainerLowest,
          ),
          child: _canvasItems.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(24),
                    child: Text(
                      'Drag blocks here from the library below\n'
                      'or tap a block to add it.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              : ReorderableListView.builder(
                  padding: const EdgeInsets.all(8),
                  itemCount: _canvasItems.length,
                  onReorderItem: (oldIndex, newIndex) {
                    setState(() {
                      if (newIndex > oldIndex) newIndex--;
                      final moved = _canvasItems.removeAt(oldIndex);
                      _canvasItems.insert(newIndex, moved);
                    });
                  },
                  itemBuilder: (context, index) {
                    final item = _canvasItems[index];
                    final block = item.block;
                    return Card(
                      key: ValueKey(item.keyId),
                      elevation: 0,
                      color: colorScheme.surfaceContainerLow,
                      margin: const EdgeInsets.only(bottom: 6),
                      child: ListTile(
                        leading: ReorderableDragStartListener(
                          index: index,
                          child: const Icon(Icons.drag_indicator),
                        ),
                        title: Text(
                          block.label,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(_blockSubtitle(block)),
                        onTap: () => unawaited(_editCanvasItem(item)),
                        trailing: IconButton(
                          tooltip: widget.isEditingRun
                              ? 'Archive from today'
                              : 'Remove block',
                          icon: const Icon(Icons.close),
                          onPressed: () => _removeCanvasItem(index),
                        ),
                      ),
                    );
                  },
                ),
        );
      },
    );
  }

  Widget _buildBlockLibraryPalette(ThemeData theme, ColorScheme colorScheme) {
    final blocks = _filteredLibraryBlocks;
    return Container(
      margin: const EdgeInsets.only(top: 10),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 12),
      decoration: BoxDecoration(
        color: colorScheme.surfaceContainer,
        border: Border(top: BorderSide(color: colorScheme.outlineVariant)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: <Widget>[
                        ChoiceChip(
                          label: const Text('All'),
                          selected: _libraryFilter == _LibraryFilter.all,
                          onSelected: (_) => setState(
                            () => _libraryFilter = _LibraryFilter.all,
                          ),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          label: const Text('Built-in'),
                          selected: _libraryFilter == _LibraryFilter.builtIn,
                          onSelected: (_) => setState(
                            () => _libraryFilter = _LibraryFilter.builtIn,
                          ),
                        ),
                        const SizedBox(width: 6),
                        ChoiceChip(
                          label: Text('Custom (${_customBlocks.length})'),
                          selected: _libraryFilter == _LibraryFilter.custom,
                          onSelected: (_) => setState(
                            () => _libraryFilter = _LibraryFilter.custom,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                TextButton.icon(
                  onPressed: _createCustomBlock,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Custom block'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 82,
              child: blocks.isEmpty
                  ? Center(
                      child: Text(
                        'No custom blocks saved yet.',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: blocks.length,
                      separatorBuilder: (_, _) => const SizedBox(width: 8),
                      itemBuilder: (context, index) {
                        final block = blocks[index];
                        final card = _PaletteBlockCard(
                          block: block,
                          icon: _iconForBlock(block),
                          onTap: () => _addBlockToCanvas(block),
                          onDelete: block.isBuiltIn
                              ? null
                              : () => unawaited(_deleteCustomBlock(block)),
                        );
                        return LongPressDraggable<ChallengeGoalBlock>(
                          data: block,
                          feedback: Material(
                            elevation: 6,
                            borderRadius: BorderRadius.circular(12),
                            child: SizedBox(
                              width: 170,
                              height: 76,
                              child: card,
                            ),
                          ),
                          childWhenDragging: Opacity(opacity: 0.4, child: card),
                          child: card,
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PaletteBlockCard extends StatelessWidget {
  const _PaletteBlockCard({
    required this.block,
    required this.icon,
    required this.onTap,
    this.onDelete,
  });

  final ChallengeGoalBlock block;
  final IconData icon;
  final VoidCallback onTap;
  final VoidCallback? onDelete;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(12),
      child: Container(
        width: 168,
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(12),
          color: block.isBuiltIn
              ? colorScheme.surfaceContainerHighest
              : colorScheme.secondaryContainer,
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Row(
              children: <Widget>[
                Icon(icon, size: 16, color: colorScheme.primary),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    block.category,
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                    overflow: TextOverflow.ellipsis,
                  ),
                ),
                if (onDelete != null)
                  GestureDetector(
                    onTap: onDelete,
                    child: Icon(
                      Icons.delete_outline,
                      size: 16,
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
              ],
            ),
            Text(
              block.label,
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: theme.textTheme.labelMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
