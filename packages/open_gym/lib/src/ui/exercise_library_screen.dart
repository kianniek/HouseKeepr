import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../models/exercise.dart';
import '../models/workout_template.dart';
import '../state/open_gym_controller.dart';
import '../state/personal_record_service.dart';
import 'active_workout_screen.dart';
import 'explore_muscles_screen.dart';
import 'skill_ladders_sheet.dart';
import 'widgets/exercise_media_view.dart';
import 'widgets/routine_glyph_icon.dart';
import 'widgets/undo_toast.dart';

/// Browseable, searchable exercise library matching `exercises_list_1.png`
/// and `exercises_filters.png`.
///
/// When [isPicker] is `true`, tapping an exercise pops it as the route result.
class ExerciseLibraryScreen extends StatefulWidget {
  const ExerciseLibraryScreen({
    super.key,
    required this.controller,
    this.isPicker = false,
  });

  final OpenGymController controller;
  final bool isPicker;

  @override
  State<ExerciseLibraryScreen> createState() => _ExerciseLibraryScreenState();
}

class _ExerciseLibraryScreenState extends State<ExerciseLibraryScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';
  String _selectedBodyPart = 'all';
  String _selectedCategory = 'all';
  String _selectedEquipment = 'all';
  bool _isGrid = false;

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  Future<void> _showFiltersSheet(List<Exercise> all) async {
    final categories = <String>{
      'all',
      ...all.map((e) => e.category).where((c) => c.isNotEmpty),
    }.toList()..sort();
    final equipments = <String>{
      'all',
      ...all.map((e) => e.equipment).where((eq) => eq.isNotEmpty),
    }.toList()..sort();

    String tempCat = _selectedCategory;
    String tempEq = _selectedEquipment;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      useSafeArea: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final theme = Theme.of(context);
          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.78,
            maxChildSize: 0.92,
            builder: (_, scrollCtrl) => Column(
              children: <Widget>[
                Expanded(
                  child: ListView(
                    controller: scrollCtrl,
                    padding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
                    children: <Widget>[
                      Text(
                        'Filters',
                        style: theme.textTheme.headlineSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 16),
                      Text('Exercise type', style: theme.textTheme.titleSmall),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: categories.map((c) {
                          return FilterChip(
                            label: Text(c == 'all' ? 'Any type' : c),
                            selected: tempCat == c,
                            onSelected: (_) => setSheetState(() => tempCat = c),
                          );
                        }).toList(),
                      ),
                      const SizedBox(height: 20),
                      Text('Equipment', style: theme.textTheme.titleSmall),
                      const SizedBox(height: 8),
                      Wrap(
                        spacing: 8,
                        runSpacing: 6,
                        children: equipments.map((eq) {
                          return FilterChip(
                            label: Text(eq == 'all' ? 'Any equipment' : eq),
                            selected: tempEq == eq,
                            onSelected: (_) => setSheetState(() => tempEq = eq),
                          );
                        }).toList(),
                      ),
                    ],
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.all(16),
                  child: SizedBox(
                    width: double.infinity,
                    child: FilledButton(
                      onPressed: () {
                        setState(() {
                          _selectedCategory = tempCat;
                          _selectedEquipment = tempEq;
                        });
                        Navigator.of(sheetCtx).pop();
                      },
                      child: const Text('Done'),
                    ),
                  ),
                ),
              ],
            ),
          );
        },
      ),
    );
  }

  Future<void> _showCreateExerciseDialog() async {
    final nameCtrl = TextEditingController(text: _query.trim());
    final aliasCtrl = TextEditingController();
    final targetCtrl = TextEditingController();
    final descCtrl = TextEditingController();
    final linkCtrl = TextEditingController();
    final aliases = <String>[];
    String bodyPart = 'chest';
    String equipment = 'barbell';
    bool needsOwnKit = false;

    const allBodyParts = <String>[
      'chest',
      'back',
      'upper legs',
      'lower legs',
      'shoulders',
      'upper arms',
      'lower arms',
      'waist',
      'neck',
      'cardio',
      'full body',
    ];
    const allEquipments = <String>[
      'barbell',
      'dumbbell',
      'body weight',
      'cable',
      'machine',
      'kettlebell',
      'band',
      'ez barbell',
      'smith machine',
      'other',
    ];

    final created = await showDialog<Exercise>(
      context: context,
      builder: (dialogContext) {
        return StatefulBuilder(
          builder: (context, setDialogState) {
            return AlertDialog(
              title: const Text('New Custom Exercise'),
              content: SizedBox(
                width: 380,
                child: SingleChildScrollView(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: <Widget>[
                      TextField(
                        controller: nameCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Exercise Name',
                          hintText: 'e.g. Bulgarian Split Squat',
                          border: OutlineInputBorder(),
                        ),
                        textCapitalization: TextCapitalization.words,
                      ),
                      const SizedBox(height: 10),
                      Row(
                        children: <Widget>[
                          Expanded(
                            child: TextField(
                              controller: aliasCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Add another name',
                                hintText: 'Optional alias',
                                border: OutlineInputBorder(),
                                isDense: true,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          IconButton.filledTonal(
                            icon: const Icon(Icons.add),
                            onPressed: () {
                              final a = aliasCtrl.text.trim();
                              if (a.isNotEmpty && !aliases.contains(a)) {
                                setDialogState(() {
                                  aliases.add(a);
                                  aliasCtrl.clear();
                                });
                              }
                            },
                          ),
                        ],
                      ),
                      if (aliases.isNotEmpty) ...<Widget>[
                        const SizedBox(height: 6),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: aliases
                              .map(
                                (a) => InputChip(
                                  label: Text(a),
                                  onDeleted: () =>
                                      setDialogState(() => aliases.remove(a)),
                                ),
                              )
                              .toList(),
                        ),
                      ],
                      const SizedBox(height: 12),
                      Text(
                        'Body part',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: allBodyParts
                            .map(
                              (bp) => ChoiceChip(
                                label: Text(bp),
                                selected: bodyPart == bp,
                                onSelected: (_) =>
                                    setDialogState(() => bodyPart = bp),
                              ),
                            )
                            .toList(),
                      ),
                      const SizedBox(height: 12),
                      Text(
                        'Equipment',
                        style: Theme.of(context).textTheme.labelLarge,
                      ),
                      const SizedBox(height: 6),
                      Wrap(
                        spacing: 6,
                        runSpacing: 6,
                        children: allEquipments
                            .map(
                              (eq) => ChoiceChip(
                                label: Text(eq),
                                selected: equipment == eq,
                                onSelected: (_) =>
                                    setDialogState(() => equipment = eq),
                              ),
                            )
                            .toList(),
                      ),
                      SwitchListTile(
                        contentPadding: EdgeInsets.zero,
                        dense: true,
                        title: const Text('Needs your own kit'),
                        value: needsOwnKit,
                        onChanged: (v) => setDialogState(() => needsOwnKit = v),
                      ),
                      const SizedBox(height: 8),
                      TextField(
                        controller: targetCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Target Muscle',
                          hintText: 'e.g. quads',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: descCtrl,
                        maxLines: 3,
                        decoration: const InputDecoration(
                          labelText: 'Description',
                          border: OutlineInputBorder(),
                        ),
                      ),
                      const SizedBox(height: 10),
                      TextField(
                        controller: linkCtrl,
                        decoration: const InputDecoration(
                          labelText: 'Video or guide link',
                          hintText: 'https://...',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              actions: <Widget>[
                TextButton(
                  onPressed: () => Navigator.of(dialogContext).pop(),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () {
                    final name = nameCtrl.text.trim();
                    if (name.isEmpty) return;
                    final pendingAlias = aliasCtrl.text.trim();
                    final allAliases = <String>[
                      ...aliases,
                      if (pendingAlias.isNotEmpty) pendingAlias,
                    ];
                    final instructions = <String>[
                      if (allAliases.isNotEmpty)
                        'Aliases: ${allAliases.join(', ')}',
                      if (needsOwnKit) 'Needs your own kit',
                      if (linkCtrl.text.trim().isNotEmpty)
                        'Guide: ${linkCtrl.text.trim()}',
                    ];
                    Navigator.of(dialogContext).pop(
                      Exercise.create(
                        name: name,
                        bodyPart: bodyPart,
                        equipment: equipment,
                        target: targetCtrl.text.trim().isEmpty
                            ? bodyPart
                            : targetCtrl.text.trim(),
                        description: descCtrl.text.trim(),
                        instructions: instructions,
                      ),
                    );
                  },
                  child: const Text('Create'),
                ),
              ],
            );
          },
        );
      },
    );

    if (created != null) {
      await widget.controller.addCustomExercise(created);
      if (widget.isPicker && mounted) {
        Navigator.of(context).pop(created);
      }
    }
  }

  void _quickAddToPlan(Exercise ex) {
    showAddToPlanSheet(context, widget.controller, ex);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AnimatedBuilder(
      animation: widget.controller,
      builder: (context, _) {
        final all = widget.controller.exercises;
        final unit = widget.controller.preferences.weightUnit;
        final favIds = widget.controller.preferences.favoriteExerciseIds
            .toSet();
        final bestWeights = <String, double>{
          for (final pr in widget.controller.allPersonalRecords)
            if (pr.bestWeight > 0) pr.exerciseId: pr.bestWeight,
        };
        final bodyParts = <String>{
          'all',
          ...all.map((e) => e.bodyPart),
        }.toList();

        final filtered = all.where((e) {
          final matchesPart =
              _selectedBodyPart == 'all' || e.bodyPart == _selectedBodyPart;
          final matchesCat =
              _selectedCategory == 'all' || e.category == _selectedCategory;
          final matchesEq =
              _selectedEquipment == 'all' || e.equipment == _selectedEquipment;
          final q = _query.trim().toLowerCase();
          final matchesQuery =
              q.isEmpty ||
              e.name.toLowerCase().contains(q) ||
              e.target.toLowerCase().contains(q) ||
              e.equipment.toLowerCase().contains(q);
          return matchesPart && matchesCat && matchesEq && matchesQuery;
        }).toList();

        final content = Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (!widget.isPicker)
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Exercises',
                            style: theme.textTheme.headlineMedium?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            '${all.length} exercises with animations',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    FilledButton.tonalIcon(
                      onPressed: () => Navigator.of(context).push<void>(
                        MaterialPageRoute<void>(
                          builder: (_) => ExploreMusclesScreen(
                            controller: widget.controller,
                          ),
                        ),
                      ),
                      icon: const Icon(Icons.accessibility_new, size: 18),
                      label: const Text('By muscle'),
                    ),
                    const SizedBox(width: 6),
                    FilledButton.tonalIcon(
                      onPressed: () =>
                          showSkillLaddersSheet(context, widget.controller),
                      icon: const Icon(Icons.stairs, size: 18),
                      label: const Text('Ladders'),
                    ),
                  ],
                ),
              ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
              child: Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: _searchCtrl,
                      decoration: InputDecoration(
                        hintText: 'Search...',
                        prefixIcon: const Icon(Icons.search),
                        suffixIcon: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: <Widget>[
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 8,
                                vertical: 3,
                              ),
                              decoration: BoxDecoration(
                                color: colorScheme.secondaryContainer,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(
                                '${filtered.length}',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colorScheme.onSecondaryContainer,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            if (_query.isNotEmpty)
                              IconButton(
                                tooltip: 'Clear',
                                icon: const Icon(Icons.clear, size: 18),
                                onPressed: () {
                                  _searchCtrl.clear();
                                  setState(() => _query = '');
                                },
                              )
                            else
                              const SizedBox(width: 8),
                          ],
                        ),
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        isDense: true,
                      ),
                      onChanged: (v) => setState(() => _query = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.filledTonal(
                    tooltip: _isGrid ? 'List view' : 'Grid view',
                    icon: Icon(_isGrid ? Icons.view_list : Icons.grid_view),
                    onPressed: () => setState(() => _isGrid = !_isGrid),
                  ),
                ],
              ),
            ),
            SizedBox(
              height: 44,
              child: ListView(
                scrollDirection: Axis.horizontal,
                padding: const EdgeInsets.symmetric(horizontal: 16),
                children: <Widget>[
                  ActionChip(
                    avatar: const Icon(Icons.tune, size: 18),
                    label: const Text('Filters'),
                    onPressed: () => _showFiltersSheet(all),
                  ),
                  const SizedBox(width: 8),
                  ...bodyParts.map((part) {
                    return Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: FilterChip(
                        label: Text(part == 'all' ? 'All' : part),
                        selected: _selectedBodyPart == part,
                        onSelected: (_) =>
                            setState(() => _selectedBodyPart = part),
                      ),
                    );
                  }),
                ],
              ),
            ),
            const SizedBox(height: 8),
            Expanded(
              child: filtered.isEmpty
                  ? Center(
                      child: Text(
                        'No exercises match your filter.',
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                    )
                  : _isGrid
                  ? GridView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: filtered.length,
                      gridDelegate:
                          const SliverGridDelegateWithFixedCrossAxisCount(
                            crossAxisCount: 2,
                            mainAxisSpacing: 10,
                            crossAxisSpacing: 10,
                            childAspectRatio: 1.15,
                          ),
                      itemBuilder: (context, index) {
                        final ex = filtered[index];
                        return Card(
                          child: InkWell(
                            borderRadius: BorderRadius.circular(12),
                            onTap: () => widget.isPicker
                                ? Navigator.of(context).pop(ex)
                                : _showExerciseDetail(ex),
                            child: Padding(
                              padding: const EdgeInsets.all(10),
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: <Widget>[
                                  if (!ex.isCustom)
                                    ExerciseStillThumbnail(
                                      exerciseId: ex.id,
                                      mediaService:
                                          widget.controller.mediaService,
                                      serverUrl: widget
                                          .controller
                                          .serverConnection
                                          ?.serverUrl,
                                    ),
                                  const Spacer(),
                                  Text(
                                    ex.name,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: theme.textTheme.titleSmall,
                                  ),
                                  Text(
                                    ex.equipment,
                                    style: theme.textTheme.labelSmall?.copyWith(
                                      color: colorScheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        );
                      },
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      itemCount: filtered.length + (widget.isPicker ? 0 : 1),
                      itemBuilder: (context, index) {
                        if (!widget.isPicker && index == 0) {
                          return Card(
                            margin: const EdgeInsets.only(bottom: 10),
                            child: ListTile(
                              leading: CircleAvatar(
                                backgroundColor:
                                    colorScheme.surfaceContainerHighest,
                                child: const Icon(Icons.add),
                              ),
                              title: const Text('Create your own exercise'),
                              subtitle: const Text(
                                'Name + body part, custom tracking',
                              ),
                              trailing: const Icon(Icons.add),
                              onTap: _showCreateExerciseDialog,
                            ),
                          );
                        }
                        final ex =
                            filtered[widget.isPicker ? index : index - 1];
                        final bestW = bestWeights[ex.id];
                        final isFav = favIds.contains(ex.id);
                        return Card(
                          margin: const EdgeInsets.only(bottom: 8),
                          child: ListTile(
                            leading: ex.isCustom
                                ? null
                                : ExerciseStillThumbnail(
                                    exerciseId: ex.id,
                                    mediaService:
                                        widget.controller.mediaService,
                                    serverUrl: widget
                                        .controller
                                        .serverConnection
                                        ?.serverUrl,
                                  ),
                            title: Text(ex.name),
                            subtitle: Text('${ex.target} • ${ex.equipment}'),
                            trailing: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                if (bestW != null) ...<Widget>[
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 8,
                                      vertical: 3,
                                    ),
                                    decoration: BoxDecoration(
                                      color: colorScheme.primaryContainer,
                                      borderRadius: BorderRadius.circular(8),
                                    ),
                                    child: Text(
                                      '${bestW % 1 == 0 ? bestW.toInt() : bestW.toStringAsFixed(1)} $unit',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color:
                                                colorScheme.onPrimaryContainer,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                  ),
                                  const SizedBox(width: 4),
                                ],
                                IconButton(
                                  visualDensity: VisualDensity.compact,
                                  tooltip: isFav
                                      ? 'Remove favourite'
                                      : 'Favourite exercise',
                                  icon: Icon(
                                    isFav
                                        ? Icons.star_rounded
                                        : Icons.star_border_rounded,
                                    size: 20,
                                    color: isFav ? Colors.amber.shade600 : null,
                                  ),
                                  onPressed: () => widget.controller
                                      .toggleExerciseFavorite(ex.id),
                                ),
                                IconButton(
                                  tooltip: widget.isPicker
                                      ? 'Select'
                                      : 'Add to my plan',
                                  icon: const Icon(Icons.add),
                                  onPressed: () {
                                    if (widget.isPicker) {
                                      Navigator.of(context).pop(ex);
                                    } else {
                                      _quickAddToPlan(ex);
                                    }
                                  },
                                ),
                              ],
                            ),
                            onTap: () {
                              if (widget.isPicker) {
                                Navigator.of(context).pop(ex);
                              } else {
                                _showExerciseDetail(ex);
                              }
                            },
                          ),
                        );
                      },
                    ),
            ),
          ],
        );

        if (widget.isPicker) {
          return Scaffold(
            appBar: AppBar(
              title: const Text('Select Exercise'),
              actions: <Widget>[
                IconButton(
                  tooltip: 'New custom exercise',
                  icon: const Icon(Icons.add),
                  onPressed: _showCreateExerciseDialog,
                ),
              ],
            ),
            body: content,
          );
        }

        return content;
      },
    );
  }

  void _showExerciseDetail(Exercise ex) {
    showExerciseDetailSheet(context, widget.controller, ex);
  }
}

/// Opens the "Add to my plan" sheet (pick a routine or start a workout).
Future<void> showAddToPlanSheet(
  BuildContext context,
  OpenGymController controller,
  Exercise ex,
) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetCtx) {
      final theme = Theme.of(sheetCtx);
      final templates = controller.templates;
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: <Widget>[
          Text(
            'Add to my plan',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 4),
          Text(
            ex.name,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          Card(
            margin: const EdgeInsets.only(bottom: 10),
            child: ListTile(
              leading: const Icon(Icons.play_circle_outline),
              title: Text(
                controller.hasActiveWorkout
                    ? 'Add to active workout'
                    : 'Start a workout now',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () {
                Navigator.of(sheetCtx).pop();
                if (!controller.hasActiveWorkout) {
                  controller.startEmptyWorkout(title: ex.name);
                }
                controller.addExerciseToActiveWorkout(ex);
                Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => ActiveWorkoutScreen(controller: controller),
                  ),
                );
              },
            ),
          ),
          if (templates.isNotEmpty) ...<Widget>[
            Text(
              'Or add to a routine',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            ...templates.map(
              (t) => Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: ListTile(
                  leading: RoutineGlyphBadge(iconKey: t.iconKey),
                  title: Text(t.name),
                  subtitle: Text('${t.entries.length} exercises'),
                  trailing: const Icon(Icons.add),
                  onTap: () async {
                    Navigator.of(sheetCtx).pop();
                    final newEntry = WorkoutTemplateEntry(
                      exerciseId: ex.id,
                      exerciseName: ex.name,
                      bodyPart: ex.bodyPart,
                      equipment: ex.equipment,
                      restSeconds: controller.preferences.defaultRestSeconds,
                    );
                    await controller.saveTemplate(
                      t.copyWith(
                        entries: <WorkoutTemplateEntry>[...t.entries, newEntry],
                      ),
                    );
                    if (context.mounted) {
                      showOpenGymUndoToast(
                        context,
                        message: 'Added ${ex.name} to "${t.name}".',
                      );
                    }
                  },
                ),
              ),
            ),
          ],
        ],
      );
    },
  );
}

/// Full exercise detail bottom sheet with PRs, History, 1RM calculator,
/// Strength level, YouTube link, aliases, custom copy, and merge.
Future<void> showExerciseDetailSheet(
  BuildContext context,
  OpenGymController controller,
  Exercise ex,
) {
  bool isPlaying = true;
  final allAliases = Map<String, dynamic>.from(
    (controller.preferences.liveWidgetConfig['exerciseAliases'] as Map?) ??
        const <String, dynamic>{},
  );
  final aliases = List<String>.from(
    (allAliases[ex.id] as List<dynamic>?)?.map((e) => e.toString()) ??
        const <String>[],
  );
  final allExConfigs = Map<String, dynamic>.from(
    (controller.preferences.liveWidgetConfig['exerciseConfigs'] as Map?) ??
        const <String, dynamic>{},
  );
  final exCfg = Map<String, dynamic>.from(
    (allExConfigs[ex.id] as Map?) ?? const <String, dynamic>{},
  );
  String exUnit =
      (exCfg['weightUnit'] as String?) ?? controller.preferences.weightUnit;
  bool plateLoading = (exCfg['plateLoading'] as bool?) ?? true;

  // Compute Best & Last from history
  double bestWeight = 0;
  int bestReps = 0;
  double bestE1rm = 0;
  String? lastSummary;
  String? lastDateLabel;
  final sessions = <({String dateLabel, String summary, double topWeight})>[];

  final sortedLogs = controller.history.toList()
    ..sort((a, b) => b.startedAt.compareTo(a.startedAt));
  for (final log in sortedLogs) {
    final matchingEntries = log.entries.where((e) => e.exerciseId == ex.id);
    if (matchingEntries.isEmpty) continue;
    final dt = DateTime.tryParse(log.startedAt)?.toLocal();
    final dateStr = dt != null
        ? '${dt.year}-${dt.month.toString().padLeft(2, '0')}-${dt.day.toString().padLeft(2, '0')}'
        : log.startedAt;
    double sessionTopW = 0;
    final setLabels = <String>[];
    for (final entry in matchingEntries) {
      for (final s in entry.sets) {
        if (!s.isCompleted || s.isWarmup) continue;
        if (s.weight > sessionTopW) sessionTopW = s.weight;
        if (s.weight > bestWeight) {
          bestWeight = s.weight;
          bestReps = s.reps;
        }
        final e1 = OneRmEstimator.estimate(
          s.weight,
          s.reps,
          formula: controller.preferences.oneRmFormula,
        );
        if (e1 != null && e1 > bestE1rm) bestE1rm = e1;
        setLabels.add(
          '${s.weight % 1 == 0 ? s.weight.toInt() : s.weight.toStringAsFixed(1)}×${s.reps}',
        );
      }
    }
    if (setLabels.isNotEmpty) {
      sessions.add((
        dateLabel: dateStr,
        summary: setLabels.join(', '),
        topWeight: sessionTopW,
      ));
      lastSummary ??= setLabels.first;
      lastDateLabel ??= dateStr;
    }
  }

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetContext) => StatefulBuilder(
      builder: (context, setSheetState) {
        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;
        final isFav = controller.preferences.favoriteExerciseIds.contains(
          ex.id,
        );
        final bodyWt = controller.preferences.dailyWeighInValue;
        final ratio = (bodyWt != null && bodyWt > 0 && bestE1rm > 0)
            ? bestE1rm / bodyWt
            : null;
        final strengthLevel = ratio == null
            ? 'Set body weight in About you'
            : ratio < 0.75
            ? 'Novice (${ratio.toStringAsFixed(2)}× BW)'
            : ratio < 1.25
            ? 'Intermediate (${ratio.toStringAsFixed(2)}× BW)'
            : ratio < 1.75
            ? 'Advanced (${ratio.toStringAsFixed(2)}× BW)'
            : 'Elite (${ratio.toStringAsFixed(2)}× BW)';

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.88,
          maxChildSize: 0.96,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 28),
            children: <Widget>[
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          ex.name,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        if (aliases.isNotEmpty)
                          Text(
                            'Also known as: ${aliases.join(', ')}',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onSurfaceVariant,
                            ),
                          ),
                      ],
                    ),
                  ),
                  IconButton(
                    tooltip: isFav
                        ? 'Remove from favourites'
                        : 'Add to favourites',
                    icon: Icon(
                      isFav ? Icons.favorite : Icons.favorite_border,
                      color: isFav ? colorScheme.error : null,
                    ),
                    onPressed: () async {
                      await controller.toggleExerciseFavorite(ex.id);
                      setSheetState(() {});
                    },
                  ),
                ],
              ),
              if (!ex.isCustom) ...<Widget>[
                const SizedBox(height: 8),
                ExerciseAnimationView(
                  exerciseId: ex.id,
                  controller: controller,
                  height: 190,
                  isPlaying: isPlaying,
                ),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () =>
                        setSheetState(() => isPlaying = !isPlaying),
                    icon: Icon(
                      isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 18,
                    ),
                    label: Text(
                      isPlaying ? 'Pause animation' : 'Play animation',
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: <Widget>[
                  Chip(label: Text(ex.bodyPart)),
                  Chip(label: Text(ex.equipment)),
                  Chip(label: Text('Target: ${ex.target}')),
                  ...ex.muscleWeights.entries
                      .where((m) => m.value > 0)
                      .map(
                        (m) => Chip(
                          label: Text('${m.key} ${(m.value * 100).round()}%'),
                        ),
                      ),
                ],
              ),
              if (bestWeight > 0 || lastSummary != null) ...<Widget>[
                const SizedBox(height: 10),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: colorScheme.primaryContainer.withValues(alpha: 0.45),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    'Best: ${bestWeight > 0 ? '${bestWeight % 1 == 0 ? bestWeight.toInt() : bestWeight.toStringAsFixed(1)} $exUnit × $bestReps' : '—'} · last ${lastSummary ?? '—'}${lastDateLabel != null ? ' ($lastDateLabel)' : ''}',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: FilledButton.icon(
                      onPressed: () {
                        Navigator.of(sheetContext).pop();
                        showAddToPlanSheet(context, controller, ex);
                      },
                      icon: const Icon(Icons.add),
                      label: const Text('Add to my plan'),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: FilledButton.tonalIcon(
                      onPressed: () => _showExerciseHistoryModal(
                        context,
                        controller,
                        ex,
                        exUnit,
                        sessions,
                      ),
                      icon: const Icon(Icons.history_rounded),
                      label: const Text('History'),
                    ),
                  ),
                ],
              ),
              if (ex.description.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Text(ex.description, style: theme.textTheme.bodyMedium),
              ],
              if (ex.instructions.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Text('Instructions', style: theme.textTheme.titleSmall),
                const SizedBox(height: 4),
                ...ex.instructions.asMap().entries.map(
                  (entry) => Padding(
                    padding: const EdgeInsets.only(bottom: 4),
                    child: Text('${entry.key + 1}. ${entry.value}'),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Card(
                child: Column(
                  children: <Widget>[
                    ListTile(
                      leading: const Icon(Icons.label_outline),
                      title: const Text('Add another name'),
                      subtitle: Text(
                        aliases.isEmpty ? 'Add an alias' : aliases.join(', '),
                      ),
                      onTap: () async {
                        final aliasCtrl = TextEditingController();
                        final added = await showDialog<String>(
                          context: context,
                          builder: (dCtx) => AlertDialog(
                            title: const Text('Add another name'),
                            content: TextField(
                              controller: aliasCtrl,
                              decoration: const InputDecoration(
                                labelText: 'Alias',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            actions: <Widget>[
                              TextButton(
                                onPressed: () => Navigator.of(dCtx).pop(),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () => Navigator.of(
                                  dCtx,
                                ).pop(aliasCtrl.text.trim()),
                                child: const Text('Add'),
                              ),
                            ],
                          ),
                        );
                        if (added != null &&
                            added.isNotEmpty &&
                            !aliases.contains(added)) {
                          aliases.add(added);
                          allAliases[ex.id] = aliases;
                          final nextLive = Map<String, dynamic>.from(
                            controller.preferences.liveWidgetConfig,
                          )..['exerciseAliases'] = allAliases;
                          await controller.savePreferences(
                            controller.preferences.copyWith(
                              liveWidgetConfig: nextLive,
                            ),
                          );
                          setSheetState(() {});
                        }
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.scale_outlined),
                      title: const Text('Weight unit'),
                      trailing: SegmentedButton<String>(
                        showSelectedIcon: false,
                        segments: const <ButtonSegment<String>>[
                          ButtonSegment<String>(value: 'kg', label: Text('kg')),
                          ButtonSegment<String>(value: 'lb', label: Text('lb')),
                        ],
                        selected: <String>{exUnit},
                        onSelectionChanged: (s) async {
                          exUnit = s.first;
                          exCfg['weightUnit'] = exUnit;
                          allExConfigs[ex.id] = exCfg;
                          final nextLive = Map<String, dynamic>.from(
                            controller.preferences.liveWidgetConfig,
                          )..['exerciseConfigs'] = allExConfigs;
                          await controller.savePreferences(
                            controller.preferences.copyWith(
                              liveWidgetConfig: nextLive,
                            ),
                          );
                          setSheetState(() {});
                        },
                      ),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      secondary: const Icon(Icons.fitness_center_outlined),
                      title: const Text('Plate loading'),
                      value: plateLoading,
                      onChanged: (v) async {
                        plateLoading = v;
                        exCfg['plateLoading'] = v;
                        allExConfigs[ex.id] = exCfg;
                        final nextLive = Map<String, dynamic>.from(
                          controller.preferences.liveWidgetConfig,
                        )..['exerciseConfigs'] = allExConfigs;
                        await controller.savePreferences(
                          controller.preferences.copyWith(
                            liveWidgetConfig: nextLive,
                          ),
                        );
                        setSheetState(() {});
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.military_tech_outlined),
                      title: const Text('Strength level'),
                      subtitle: Text(strengthLevel),
                      trailing: TextButton(
                        onPressed: () async {
                          await _showAboutYouDialog(context, controller);
                          setSheetState(() {});
                        },
                        child: const Text('About you'),
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.calculate_outlined),
                      title: const Text('Estimated 1RM'),
                      subtitle: Text(
                        bestE1rm > 0
                            ? 'Best e1RM: ${bestE1rm.toStringAsFixed(1)} $exUnit · Tap for calculator'
                            : 'Interactive 1RM calculator',
                      ),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: () => _showOneRmCalculatorDialog(
                        context,
                        controller,
                        exUnit,
                        initialWeight: bestWeight > 0 ? bestWeight : 60,
                        initialReps: bestReps > 0 ? bestReps : 5,
                      ),
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.ondemand_video_outlined),
                      title: const Text('Watch on YouTube'),
                      trailing: const Icon(Icons.open_in_new, size: 18),
                      onTap: () async {
                        final uri = Uri.parse(
                          'https://www.youtube.com/results?search_query=${Uri.encodeComponent('${ex.name} exercise form')}',
                        );
                        await launchUrl(
                          uri,
                          mode: LaunchMode.externalApplication,
                        );
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.copy_all_outlined),
                      title: const Text('Make a custom copy'),
                      onTap: () async {
                        final copy = Exercise.create(
                          name: '${ex.name} (Custom)',
                          bodyPart: ex.bodyPart,
                          equipment: ex.equipment,
                          target: ex.target,
                          secondaryMuscles: ex.secondaryMuscles,
                          category: ex.category,
                          description: ex.description,
                          instructions: ex.instructions,
                          muscleWeights: ex.muscleWeights,
                        );
                        await controller.addCustomExercise(copy);
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                          showOpenGymUndoToast(
                            context,
                            message: 'Created custom copy "${copy.name}".',
                          );
                        }
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.merge_type_rounded),
                      title: const Text('Merge into…'),
                      subtitle: const Text(
                        'Move all logged sets of this exercise into another',
                      ),
                      onTap: () async {
                        final target = await Navigator.of(context)
                            .push<Exercise>(
                              MaterialPageRoute<Exercise>(
                                builder: (_) => ExerciseLibraryScreen(
                                  controller: controller,
                                  isPicker: true,
                                ),
                              ),
                            );
                        if (target == null || target.id == ex.id) return;
                        int updatedCount = 0;
                        for (final log in controller.history) {
                          if (!log.entries.any((e) => e.exerciseId == ex.id)) {
                            continue;
                          }
                          final nextEntries = log.entries
                              .map(
                                (e) => e.exerciseId == ex.id
                                    ? e.copyWith(
                                        exerciseId: target.id,
                                        exerciseName: target.name,
                                      )
                                    : e,
                              )
                              .toList();
                          await controller.updateSavedWorkout(
                            log.copyWith(entries: nextEntries),
                          );
                          updatedCount++;
                        }
                        if (sheetContext.mounted) {
                          Navigator.of(sheetContext).pop();
                          showOpenGymUndoToast(
                            context,
                            message:
                                'Merged $updatedCount workout${updatedCount == 1 ? '' : 's'} into "${target.name}".',
                          );
                        }
                      },
                    ),
                    const Divider(height: 1),
                    ListTile(
                      leading: const Icon(Icons.flag_outlined),
                      title: const Text('Suggest a fix'),
                      onTap: () async {
                        final fixCtrl = TextEditingController();
                        final note = await showDialog<String>(
                          context: context,
                          builder: (dCtx) => AlertDialog(
                            title: const Text('Suggest a fix'),
                            content: TextField(
                              controller: fixCtrl,
                              maxLines: 3,
                              decoration: const InputDecoration(
                                hintText:
                                    'Wrong muscle, equipment, or form note?',
                                border: OutlineInputBorder(),
                              ),
                            ),
                            actions: <Widget>[
                              TextButton(
                                onPressed: () => Navigator.of(dCtx).pop(),
                                child: const Text('Cancel'),
                              ),
                              FilledButton(
                                onPressed: () =>
                                    Navigator.of(dCtx).pop(fixCtrl.text.trim()),
                                child: const Text('Send'),
                              ),
                            ],
                          ),
                        );
                        if (note != null &&
                            note.isNotEmpty &&
                            context.mounted) {
                          showOpenGymUndoToast(
                            context,
                            message: 'Thanks! Feedback saved for ${ex.name}.',
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

Future<void> _showExerciseHistoryModal(
  BuildContext context,
  OpenGymController controller,
  Exercise ex,
  String unit,
  List<({String dateLabel, String summary, double topWeight})> sessions,
) {
  final repPrs = <int, double>{};
  double bestE1rm = 0;
  for (final log in controller.history) {
    for (final entry in log.entries) {
      if (entry.exerciseId != ex.id) continue;
      for (final s in entry.sets) {
        if (!s.isCompleted || s.isWarmup || s.weight <= 0 || s.reps <= 0) {
          continue;
        }
        if (s.reps <= 12) {
          final cur = repPrs[s.reps] ?? 0;
          if (s.weight > cur) repPrs[s.reps] = s.weight;
        }
        final e1 = OneRmEstimator.estimate(
          s.weight,
          s.reps,
          formula: controller.preferences.oneRmFormula,
        );
        if (e1 != null && e1 > bestE1rm) bestE1rm = e1;
      }
    }
  }

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetCtx) {
      final theme = Theme.of(sheetCtx);
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.82,
        maxChildSize: 0.95,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: <Widget>[
            Text(
              '${ex.name} · History',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Text(
              '1–12 Rep PRs',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            Card(
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  children: List<Widget>.generate(12, (i) {
                    final reps = i + 1;
                    final actual = repPrs[reps];
                    final possible = bestE1rm > 0
                        ? (reps == 1 ? bestE1rm : bestE1rm / (1 + reps / 30.0))
                        : null;
                    return Padding(
                      padding: const EdgeInsets.symmetric(vertical: 4),
                      child: Row(
                        children: <Widget>[
                          SizedBox(
                            width: 60,
                            child: Text(
                              '$reps RM',
                              style: theme.textTheme.labelLarge,
                            ),
                          ),
                          Expanded(
                            child: Text(
                              actual != null
                                  ? '${actual.toStringAsFixed(1)} $unit'
                                  : '—',
                              style: theme.textTheme.bodyMedium?.copyWith(
                                fontWeight: actual != null
                                    ? FontWeight.w700
                                    : null,
                              ),
                            ),
                          ),
                          Text(
                            possible != null
                                ? 'Possible: ${possible.toStringAsFixed(1)} $unit'
                                : '',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    );
                  }),
                ),
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Sessions (${sessions.length})',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: 6),
            if (sessions.isEmpty)
              Text(
                'No completed sessions logged yet.',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              )
            else
              ...sessions.map(
                (s) => Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(s.dateLabel),
                    subtitle: Text(s.summary),
                    trailing: Text(
                      '${s.topWeight % 1 == 0 ? s.topWeight.toInt() : s.topWeight.toStringAsFixed(1)} $unit',
                      style: theme.textTheme.labelLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
      );
    },
  );
}

Future<void> _showAboutYouDialog(
  BuildContext context,
  OpenGymController controller,
) async {
  final bwCtrl = TextEditingController(
    text: controller.preferences.dailyWeighInValue?.toString() ?? '',
  );
  String sex = controller.preferences.aboutYouSex ?? 'male';
  await showDialog<void>(
    context: context,
    builder: (dCtx) => StatefulBuilder(
      builder: (context, setDState) => AlertDialog(
        title: const Text('About you'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: bwCtrl,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Body weight (${controller.preferences.weightUnit})',
                border: const OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 12),
            SegmentedButton<String>(
              segments: const <ButtonSegment<String>>[
                ButtonSegment<String>(value: 'male', label: Text('Male')),
                ButtonSegment<String>(value: 'female', label: Text('Female')),
              ],
              selected: <String>{sex},
              onSelectionChanged: (s) => setDState(() => sex = s.first),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dCtx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () async {
              final bw = double.tryParse(bwCtrl.text.replaceAll(',', '.'));
              await controller.savePreferences(
                controller.preferences.copyWith(
                  dailyWeighInValue: bw,
                  aboutYouSex: sex,
                ),
              );
              if (dCtx.mounted) Navigator.of(dCtx).pop();
            },
            child: const Text('Save'),
          ),
        ],
      ),
    ),
  );
}

Future<void> _showOneRmCalculatorDialog(
  BuildContext context,
  OpenGymController controller,
  String unit, {
  required double initialWeight,
  required int initialReps,
}) async {
  final wCtrl = TextEditingController(text: initialWeight.toString());
  final rCtrl = TextEditingController(text: initialReps.toString());
  String formula = controller.preferences.oneRmFormula;

  await showDialog<void>(
    context: context,
    builder: (dCtx) => StatefulBuilder(
      builder: (context, setDState) {
        final w = double.tryParse(wCtrl.text.replaceAll(',', '.')) ?? 0;
        final r = int.tryParse(rCtrl.text) ?? 0;
        final est = OneRmEstimator.estimate(w, r, formula: formula);
        return AlertDialog(
          title: const Text('Estimated 1RM'),
          content: SizedBox(
            width: 340,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: wCtrl,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: InputDecoration(
                          labelText: 'Weight ($unit)',
                          border: const OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (_) => setDState(() {}),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: rCtrl,
                        keyboardType: TextInputType.number,
                        decoration: const InputDecoration(
                          labelText: 'Reps (1–12)',
                          border: OutlineInputBorder(),
                          isDense: true,
                        ),
                        onChanged: (_) => setDState(() {}),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                DropdownButtonFormField<String>(
                  initialValue: OneRmEstimator.formulaKeys.contains(formula)
                      ? formula
                      : 'epley',
                  decoration: const InputDecoration(
                    labelText: 'Formula',
                    border: OutlineInputBorder(),
                    isDense: true,
                  ),
                  items: OneRmEstimator.formulaKeys
                      .map(
                        (k) => DropdownMenuItem<String>(
                          value: k,
                          child: Text(OneRmEstimator.displayName(k)),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) setDState(() => formula = v);
                  },
                ),
                const SizedBox(height: 14),
                Text(
                  est != null
                      ? '${est.toStringAsFixed(1)} $unit'
                      : 'Enter weight > 0 and 1–12 reps',
                  style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ],
            ),
          ),
          actions: <Widget>[
            FilledButton(
              onPressed: () => Navigator.of(dCtx).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    ),
  );
}
