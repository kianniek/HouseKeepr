import 'dart:async';

import 'package:flutter/material.dart';

import '../ai/nutrition_estimator.dart';
import '../ml/nutrition_catalog.dart';
import '../ml/nutrition_mapper.dart';
import '../models/meal_log.dart';
import '../models/meal_type.dart';
import '../models/nutrition_food.dart';
import 'food_note_line_row.dart';

/// Amy-style plain-text inline food logging card synchronized with daily totals.
class FoodNoteCard extends StatefulWidget {
  const FoodNoteCard({
    super.key,
    required this.selectedDate,
    required this.dayLogs,
    required this.catalog,
    required this.estimator,
    required this.isAiModelReady,
    this.recentFoodIds = const <String>[],
    required this.onUpsertMealLog,
    required this.onDeleteMealLog,
    required this.onInspectMealLog,
    required this.onRefineUnrecognizedLine,
    this.onOpenAiModelManager,
  });

  final DateTime selectedDate;
  final List<MealLog> dayLogs;
  final NutritionCatalog catalog;
  final NutritionEstimator estimator;
  final bool isAiModelReady;
  final List<String> recentFoodIds;
  final Future<MealLog> Function(MealLog log, {required bool isUpdate})
      onUpsertMealLog;
  final Future<void> Function(String mealLogId) onDeleteMealLog;
  final Future<void> Function(MealLog log, NutritionEstimate? estimate)
      onInspectMealLog;
  final Future<MealLog?> Function(String rawText, MealType mealType)
      onRefineUnrecognizedLine;
  final VoidCallback? onOpenAiModelManager;

  @override
  State<FoodNoteCard> createState() => _FoodNoteCardState();
}

class _NoteLineItem {
  _NoteLineItem({
    required this.localId,
    this.mealLogId,
    this.linkedLog,
    this.targetMealType,
    required this.controller,
    required this.focusNode,
  });

  final String localId;
  String? mealLogId;
  MealLog? linkedLog;
  MealType? targetMealType;
  final TextEditingController controller;
  final FocusNode focusNode;
  Timer? debounceTimer;
  int generation = 0;
  bool isEstimating = false;
  bool isUnrecognized = false;
  bool isDirty = false;
  NutritionEstimate? lastEstimate;
  VoidCallback? focusListener;

  void dispose() {
    debounceTimer?.cancel();
    if (focusListener != null) {
      focusNode.removeListener(focusListener!);
    }
    controller.dispose();
    focusNode.dispose();
  }
}

class _FoodNoteCardState extends State<FoodNoteCard> {
  static const Duration _debounceDuration = Duration(milliseconds: 650);
  static const String _autoMealSlotKey = 'auto';

  final List<_NoteLineItem> _lines = <_NoteLineItem>[];
  MealType? _selectedMealType;
  int _nextLocalId = 0;

  @override
  void initState() {
    super.initState();
    _rebuildLinesFromLogs(widget.dayLogs);
  }

  @override
  void didUpdateWidget(covariant FoodNoteCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!_isSameLocalDay(oldWidget.selectedDate, widget.selectedDate)) {
      _disposeAllLines();
      _rebuildLinesFromLogs(widget.dayLogs);
      return;
    }
    _reconcileLines(widget.dayLogs);
  }

  @override
  void dispose() {
    _disposeAllLines();
    super.dispose();
  }

  bool _isSameLocalDay(DateTime a, DateTime b) {
    final la = a.toLocal();
    final lb = b.toLocal();
    return la.year == lb.year && la.month == lb.month && la.day == lb.day;
  }

  void _disposeAllLines() {
    for (final line in _lines) {
      line.dispose();
    }
    _lines.clear();
  }

  _NoteLineItem _createLine({
    String text = '',
    MealLog? linkedLog,
    MealType? targetMealType,
  }) {
    final controller = TextEditingController(text: text);
    final focusNode = FocusNode();
    final line = _NoteLineItem(
      localId: 'note_line_${_nextLocalId++}',
      mealLogId: linkedLog?.id,
      linkedLog: linkedLog,
      targetMealType: targetMealType,
      controller: controller,
      focusNode: focusNode,
    );
    void onFocusChanged() {
      if (!mounted) return;
      if (!focusNode.hasFocus &&
          line.isDirty &&
          line.controller.text.trim().isNotEmpty) {
        line.debounceTimer?.cancel();
        unawaited(_estimateLine(line));
      } else {
        setState(() {});
      }
    }

    line.focusListener = onFocusChanged;
    focusNode.addListener(onFocusChanged);
    return line;
  }

  void _rebuildLinesFromLogs(List<MealLog> logs) {
    for (final log in logs) {
      _lines.add(
        _createLine(
          text: log.rawNoteText ?? log.foodName,
          linkedLog: log,
          targetMealType: log.mealType,
        ),
      );
    }
    _ensureTrailingEmptyLine();
  }

  void _reconcileLines(List<MealLog> dayLogs) {
    final logsById = <String, MealLog>{
      for (final log in dayLogs) log.id: log,
    };

    final toRemove = <_NoteLineItem>[];
    final linkedIds = <String>{};
    for (final line in _lines) {
      final id = line.mealLogId;
      if (id == null) continue;
      final updated = logsById[id];
      if (updated == null) {
        if (!line.isEstimating) {
          toRemove.add(line);
        }
        continue;
      }
      linkedIds.add(id);
      if (line.linkedLog != updated) {
        line.linkedLog = updated;
        if (!line.isDirty && !line.isEstimating && !line.focusNode.hasFocus) {
          final targetText = updated.rawNoteText ?? updated.foodName;
          if (line.controller.text != targetText) {
            line.controller.text = targetText;
          }
          line.isUnrecognized = false;
        }
      }
    }

    for (final line in toRemove) {
      line.dispose();
      _lines.remove(line);
    }

    var insertAt = _lines.length;
    if (insertAt > 0 &&
        _lines.last.mealLogId == null &&
        _lines.last.controller.text.trim().isEmpty) {
      insertAt -= 1;
    }

    for (final log in dayLogs) {
      if (linkedIds.contains(log.id)) continue;
      _lines.insert(
        insertAt,
        _createLine(
          text: log.rawNoteText ?? log.foodName,
          linkedLog: log,
          targetMealType: log.mealType,
        ),
      );
      insertAt++;
    }

    _ensureTrailingEmptyLine();
  }

  void _ensureTrailingEmptyLine() {
    if (_lines.isEmpty ||
        _lines.last.mealLogId != null ||
        _lines.last.controller.text.trim().isNotEmpty) {
      _lines.add(_createLine(targetMealType: _selectedMealType));
    }
  }

  MealType _resolveEffectiveMealType(_NoteLineItem line) {
    return line.linkedLog?.mealType ??
        line.targetMealType ??
        _selectedMealType ??
        MealType.defaultForLocalTime(DateTime.now());
  }

  DateTime _resolveLoggedAtForSelectedDate() {
    final now = DateTime.now();
    final target = widget.selectedDate.toLocal();
    if (target.year == now.year &&
        target.month == now.month &&
        target.day == now.day) {
      return now;
    }
    return DateTime(
      target.year,
      target.month,
      target.day,
      now.hour,
      now.minute,
      now.second,
    );
  }

  void _onLineChanged(_NoteLineItem line, String value) {
    line.debounceTimer?.cancel();
    line.generation++;
    line.isDirty = true;
    line.isUnrecognized = false;

    if (value.trim().isEmpty) {
      line.isDirty = false;
      line.isEstimating = false;
      final idToDelete = line.mealLogId;
      line.mealLogId = null;
      line.linkedLog = null;
      line.lastEstimate = null;
      _ensureTrailingEmptyLine();
      setState(() {});
      if (idToDelete != null) {
        unawaited(widget.onDeleteMealLog(idToDelete));
      }
      return;
    }

    if (identical(_lines.last, line)) {
      _lines.add(_createLine(targetMealType: _selectedMealType));
    }
    setState(() {});
    line.debounceTimer = Timer(_debounceDuration, () {
      if (mounted) {
        unawaited(_estimateLine(line));
      }
    });
  }

  void _onLineSubmitted(_NoteLineItem line, String value) {
    line.debounceTimer?.cancel();
    if (value.trim().isNotEmpty) {
      unawaited(_estimateLine(line));
    }
    final index = _lines.indexOf(line);
    if (index == -1) return;
    if (index == _lines.length - 1) {
      _lines.add(_createLine(targetMealType: _selectedMealType));
      setState(() {});
    }
    if (index + 1 < _lines.length) {
      _lines[index + 1].focusNode.requestFocus();
    }
  }

  void _onBackspaceEmpty(_NoteLineItem line) {
    final index = _lines.indexOf(line);
    if (index <= 0 || _lines.length <= 1) return;
    if (line.mealLogId != null || line.controller.text.isNotEmpty) return;

    final previous = _lines[index - 1];
    line.dispose();
    _lines.removeAt(index);
    setState(() {});
    previous.focusNode.requestFocus();
    previous.controller.selection = TextSelection.collapsed(
      offset: previous.controller.text.length,
    );
  }

  Future<void> _estimateLine(_NoteLineItem line) async {
    final trimmed = line.controller.text.trim();
    if (trimmed.isEmpty) return;

    final token = ++line.generation;
    setState(() {
      line.isEstimating = true;
      line.isDirty = false;
      line.isUnrecognized = false;
    });

    NutritionEstimate? estimate;
    try {
      estimate = await widget.estimator.estimate(foodName: trimmed);
    } catch (_) {
      estimate = null;
    }

    if (!mounted || line.generation != token) return;

    final isFallback = estimate == null ||
        (estimate.source == NutritionEstimateSource.localCatalog &&
            estimate.matchKind == NutritionMatchKind.fallback);

    if (isFallback) {
      setState(() {
        line.isEstimating = false;
        line.isUnrecognized = true;
        line.lastEstimate = estimate;
      });
      return;
    }

    final resolvedTitle = (estimate.cleanedTitle?.trim().isNotEmpty ?? false)
        ? estimate.cleanedTitle!.trim()
        : trimmed;
    final existing = line.linkedLog;
    final MealLog entry;
    if (existing != null) {
      entry = existing.copyWith(
        foodName: resolvedTitle,
        foodId: estimate.matchedFood?.id,
        clearFoodId: estimate.matchedFood == null,
        servingGrams: estimate.servingGrams,
        kcal: estimate.kcal,
        proteinGrams: estimate.proteinGrams,
        carbsGrams: estimate.carbsGrams,
        fatGrams: estimate.fatGrams,
        rawNoteText: trimmed,
        estimationSource: estimate.source.name,
      );
    } else {
      entry = MealLog.create(
        foodName: resolvedTitle,
        foodId: estimate.matchedFood?.id,
        mealType: _resolveEffectiveMealType(line),
        servingGrams: estimate.servingGrams,
        kcal: estimate.kcal,
        proteinGrams: estimate.proteinGrams,
        carbsGrams: estimate.carbsGrams,
        fatGrams: estimate.fatGrams,
        loggedAt: _resolveLoggedAtForSelectedDate(),
        rawNoteText: trimmed,
        estimationSource: estimate.source.name,
      );
    }

    try {
      final saved = await widget.onUpsertMealLog(
        entry,
        isUpdate: existing != null,
      );

      if (!mounted || line.generation != token) return;
      setState(() {
        line.linkedLog = saved;
        line.mealLogId = saved.id;
        line.lastEstimate = estimate;
        line.isEstimating = false;
        line.isUnrecognized = false;
      });
    } catch (_) {
      if (!mounted || line.generation != token) return;
      setState(() {
        line.isEstimating = false;
      });
    }
  }

  Future<void> _onTapPill(_NoteLineItem line) async {
    final existing = line.linkedLog;
    if (existing != null && !line.isUnrecognized) {
      await widget.onInspectMealLog(existing, line.lastEstimate);
      return;
    }

    final rawText = line.controller.text.trim();
    if (rawText.isEmpty) return;

    final createdOrUpdated = await widget.onRefineUnrecognizedLine(
      rawText,
      _resolveEffectiveMealType(line),
    );
    if (!mounted || createdOrUpdated == null) return;
    setState(() {
      line.linkedLog = createdOrUpdated;
      line.mealLogId = createdOrUpdated.id;
      line.isUnrecognized = false;
      line.isDirty = false;
      line.controller.text =
          createdOrUpdated.rawNoteText ?? createdOrUpdated.foodName;
    });
  }

  _NoteLineItem? _focusedLine() {
    for (final line in _lines) {
      if (line.focusNode.hasFocus) return line;
    }
    return null;
  }

  List<NutritionFood> _suggestionsFor(_NoteLineItem focused) {
    final query = focused.controller.text.trim();
    if (query.length >= 2) {
      return widget.catalog.search(query, limit: 4);
    }
    final suggestions = <NutritionFood>[];
    final seenIds = <String>{};
    for (final id in widget.recentFoodIds) {
      final food = widget.catalog.findById(id);
      if (food != null && seenIds.add(food.id)) {
        suggestions.add(food);
        if (suggestions.length >= 4) return suggestions;
      }
    }
    for (final food in widget.catalog.foods) {
      if (seenIds.add(food.id)) {
        suggestions.add(food);
        if (suggestions.length >= 4) break;
      }
    }
    return suggestions;
  }

  void _applySuggestion(_NoteLineItem focused, NutritionFood food) {
    focused.debounceTimer?.cancel();
    focused.controller.text = food.name;
    focused.controller.selection = TextSelection.collapsed(
      offset: food.name.length,
    );
    if (identical(_lines.last, focused)) {
      _lines.add(_createLine(targetMealType: _selectedMealType));
    }
    unawaited(_estimateLine(focused));
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final focused = _focusedLine();
    final suggestions =
        focused != null ? _suggestionsFor(focused) : const <NutritionFood>[];

    return Card(
      elevation: 0,
      color: colorScheme.surfaceContainerHighest,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            _buildHeader(theme, colorScheme),
            const SizedBox(height: 6),
            ...List<Widget>.generate(_lines.length, (index) {
              final line = _lines[index];
              final isLast = index == _lines.length - 1;
              return Column(
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (index > 0)
                    Divider(
                      height: 1,
                      color: colorScheme.outlineVariant.withValues(alpha: 0.45),
                    ),
                  FoodNoteLineRow(
                    key: ValueKey<String>(line.localId),
                    controller: line.controller,
                    focusNode: line.focusNode,
                    hintText: isLast
                        ? 'Type a meal, e.g. 40g muesli en 50g kwark...'
                        : null,
                    isEstimating: line.isEstimating,
                    isUnrecognized: line.isUnrecognized,
                    linkedLog: line.linkedLog,
                    lastEstimate: line.lastEstimate,
                    canRemoveOnBackspace: index > 0 && line.mealLogId == null,
                    onChanged: (val) => _onLineChanged(line, val),
                    onSubmitted: (val) => _onLineSubmitted(line, val),
                    onBackspaceEmpty: () => _onBackspaceEmpty(line),
                    onTapPill: () => unawaited(_onTapPill(line)),
                    onTapAdd: () {
                      if (line.controller.text.trim().isNotEmpty) {
                        line.debounceTimer?.cancel();
                        unawaited(_estimateLine(line));
                      } else {
                        line.focusNode.requestFocus();
                      }
                    },
                  ),
                ],
              );
            }),
            if (focused != null && suggestions.isNotEmpty) ...<Widget>[
              const SizedBox(height: 6),
              SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: Row(
                  children: suggestions
                      .map(
                        (food) => Padding(
                          padding: const EdgeInsets.only(right: 6),
                          child: ActionChip(
                            visualDensity: VisualDensity.compact,
                            label: Text(
                              food.name,
                              style: theme.textTheme.labelSmall,
                            ),
                            onPressed: () => _applySuggestion(focused, food),
                          ),
                        ),
                      )
                      .toList(),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildHeader(ThemeData theme, ColorScheme colorScheme) {
    final currentSlotLabel = _selectedMealType?.label ?? 'Auto';

    return Row(
      children: <Widget>[
        Expanded(
          child: Row(
            children: <Widget>[
              Text(
                'Quick Food Notes',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: widget.onOpenAiModelManager,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: widget.isAiModelReady
                        ? colorScheme.primaryContainer
                        : colorScheme.surfaceContainer,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(
                        widget.isAiModelReady
                            ? Icons.auto_awesome_rounded
                            : Icons.menu_book_rounded,
                        size: 12,
                        color: widget.isAiModelReady
                            ? colorScheme.onPrimaryContainer
                            : colorScheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        widget.isAiModelReady ? 'AI' : 'Catalog',
                        style: theme.textTheme.labelSmall?.copyWith(
                          color: widget.isAiModelReady
                              ? colorScheme.onPrimaryContainer
                              : colorScheme.onSurfaceVariant,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        PopupMenuButton<String>(
          tooltip: 'Target meal slot',
          initialValue: _selectedMealType?.name ?? _autoMealSlotKey,
          onSelected: (value) {
            final next = value == _autoMealSlotKey
                ? null
                : MealType.fromString(value);
            setState(() {
              _selectedMealType = next;
              final focused = _focusedLine();
              if (focused != null && focused.mealLogId == null) {
                focused.targetMealType = next;
              }
            });
          },
          itemBuilder: (_) => <PopupMenuEntry<String>>[
            const PopupMenuItem<String>(
              value: _autoMealSlotKey,
              child: Text('Auto'),
            ),
            ...MealType.values.map(
              (type) => PopupMenuItem<String>(
                value: type.name,
                child: Text(type.label),
              ),
            ),
          ],
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            decoration: BoxDecoration(
              color: colorScheme.surface,
              borderRadius: BorderRadius.circular(16),
              border: Border.all(
                color: colorScheme.outlineVariant.withValues(alpha: 0.7),
              ),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  currentSlotLabel,
                  style: theme.textTheme.labelMedium?.copyWith(
                    fontWeight: FontWeight.w500,
                  ),
                ),
                const SizedBox(width: 2),
                Icon(
                  Icons.arrow_drop_down_rounded,
                  size: 18,
                  color: colorScheme.onSurfaceVariant,
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
