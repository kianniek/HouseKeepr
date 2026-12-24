import 'package:flutter/material.dart';

import '../models/exercise.dart';
import '../state/open_gym_controller.dart';
import 'active_workout_screen.dart';
import 'exercise_library_screen.dart';
import 'widgets/body_map_widget.dart';
import 'widgets/exercise_media_view.dart';

/// Interactive muscle explorer matching `explore_muscles.png` & `explore_muscles_selected.png`.
class ExploreMusclesScreen extends StatefulWidget {
  const ExploreMusclesScreen({super.key, required this.controller});

  final OpenGymController controller;

  @override
  State<ExploreMusclesScreen> createState() => _ExploreMusclesScreenState();
}

class _ExploreMusclesScreenState extends State<ExploreMusclesScreen> {
  final Set<String> _selectedMuscles = <String>{};
  String _selectedCategory = 'All';
  bool _matchAll = true;
  bool _cardsView = false;
  String _search = '';

  static const List<String> _categories = <String>[
    'All',
    'Chest',
    'Back',
    'Shoulders',
    'Arms',
    'Legs & Core',
  ];

  static const Map<
    String,
    ({String category, List<String> bodyParts, List<String> keywords})
  >
  _muscleRegions =
      <
        String,
        ({String category, List<String> bodyParts, List<String> keywords})
      >{
        'chest': (
          category: 'Chest',
          bodyParts: <String>['chest'],
          keywords: <String>['pectoral', 'chest', 'pec'],
        ),
        'upper-chest': (
          category: 'Chest',
          bodyParts: <String>['chest'],
          keywords: <String>['incline', 'clavicular', 'upper chest'],
        ),
        'deltoids': (
          category: 'Shoulders',
          bodyParts: <String>['shoulders'],
          keywords: <String>['delt', 'shoulder'],
        ),
        'rear-delts': (
          category: 'Shoulders',
          bodyParts: <String>['shoulders'],
          keywords: <String>['rear', 'posterior'],
        ),
        'trapezius': (
          category: 'Back',
          bodyParts: <String>['back', 'neck'],
          keywords: <String>['trap', 'trapezius'],
        ),
        'upper-back': (
          category: 'Back',
          bodyParts: <String>['back'],
          keywords: <String>['upper back', 'rhomboid', 'row'],
        ),
        'lats': (
          category: 'Back',
          bodyParts: <String>['back'],
          keywords: <String>['lat', 'latissimus'],
        ),
        'lower-back': (
          category: 'Back',
          bodyParts: <String>['back'],
          keywords: <String>['lower back', 'erector', 'spine'],
        ),
        'biceps': (
          category: 'Arms',
          bodyParts: <String>['upper arms'],
          keywords: <String>['bicep'],
        ),
        'triceps': (
          category: 'Arms',
          bodyParts: <String>['upper arms'],
          keywords: <String>['tricep'],
        ),
        'forearm': (
          category: 'Arms',
          bodyParts: <String>['lower arms'],
          keywords: <String>['forearm', 'wrist'],
        ),
        'abs': (
          category: 'Legs & Core',
          bodyParts: <String>['waist'],
          keywords: <String>['abs', 'abdomin', 'core', 'plank'],
        ),
        'obliques': (
          category: 'Legs & Core',
          bodyParts: <String>['waist'],
          keywords: <String>['oblique', 'twist', 'side'],
        ),
        'hip-flexors': (
          category: 'Legs & Core',
          bodyParts: <String>['waist', 'upper legs'],
          keywords: <String>['hip', 'leg raise'],
        ),
        'gluteal': (
          category: 'Legs & Core',
          bodyParts: <String>['upper legs'],
          keywords: <String>['glute'],
        ),
        'quadriceps': (
          category: 'Legs & Core',
          bodyParts: <String>['upper legs'],
          keywords: <String>['quad'],
        ),
        'hamstring': (
          category: 'Legs & Core',
          bodyParts: <String>['upper legs'],
          keywords: <String>['hamstring'],
        ),
        'adductors': (
          category: 'Legs & Core',
          bodyParts: <String>['upper legs'],
          keywords: <String>['adductor'],
        ),
        'abductors': (
          category: 'Legs & Core',
          bodyParts: <String>['upper legs'],
          keywords: <String>['abductor'],
        ),
        'calves': (
          category: 'Legs & Core',
          bodyParts: <String>['lower legs'],
          keywords: <String>['calv', 'calf'],
        ),
        'neck': (
          category: 'Shoulders',
          bodyParts: <String>['neck'],
          keywords: <String>['neck'],
        ),
      };

  bool _matchesMuscle(Exercise ex, String muscleKey) {
    final spec = _muscleRegions[muscleKey];
    if (spec == null) return false;
    final targetLower = ex.target.toLowerCase();
    final secLower = ex.secondaryMuscles.map((s) => s.toLowerCase()).toList();
    final nameLower = ex.name.toLowerCase();
    if (spec.bodyParts.contains(ex.bodyPart)) return true;
    for (final kw in spec.keywords) {
      if (targetLower.contains(kw) ||
          nameLower.contains(kw) ||
          secLower.any((s) => s.contains(kw))) {
        return true;
      }
    }
    return false;
  }

  bool _isPrimaryMatch(Exercise ex) {
    if (_selectedMuscles.isEmpty) return true;
    for (final m in _selectedMuscles) {
      final spec = _muscleRegions[m];
      if (spec == null) continue;
      if (spec.bodyParts.contains(ex.bodyPart) ||
          spec.keywords.any((kw) => ex.target.toLowerCase().contains(kw))) {
        return true;
      }
    }
    return false;
  }

  void _toggleMuscle(String key) {
    setState(() {
      if (_selectedMuscles.contains(key)) {
        _selectedMuscles.remove(key);
      } else {
        _selectedMuscles.add(key);
      }
    });
  }

  List<Exercise> _filteredExercises() {
    final all = widget.controller.exercises;
    return all.where((ex) {
      if (_search.isNotEmpty &&
          !ex.name.toLowerCase().contains(_search.toLowerCase())) {
        return false;
      }
      if (_selectedMuscles.isEmpty) return true;
      final matches = _selectedMuscles.map((m) => _matchesMuscle(ex, m));
      return _matchAll ? matches.every((b) => b) : matches.any((b) => b);
    }).toList();
  }

  void _buildSession(List<Exercise> matching) {
    if (matching.isEmpty) return;
    widget.controller.startEmptyWorkout(title: 'Targeted Muscle Session');
    for (final ex in matching.take(5)) {
      widget.controller.addExerciseToActiveWorkout(ex);
    }
    Navigator.of(context).push<void>(
      MaterialPageRoute<void>(
        builder: (_) => ActiveWorkoutScreen(controller: widget.controller),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final allExercises = widget.controller.exercises;
    final matching = _filteredExercises();
    final visibleRegions = _muscleRegions.entries.where(
      (e) =>
          _selectedCategory == 'All' || e.value.category == _selectedCategory,
    );

    return Scaffold(
      appBar: AppBar(title: const Text('Explore muscles')),
      body: ListView(
        padding: const EdgeInsets.all(16),
        children: <Widget>[
          Text(
            'Choose a muscle to see exercises that train it, or build a session from it.',
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 12),
          BodyMapWidget(
            weeklySetsByBodyPart: const <String, int>{},
            selectedMuscles: _selectedMuscles,
            onToggleMuscle: _toggleMuscle,
            showHeader: false,
          ),
          const SizedBox(height: 12),
          SizedBox(
            height: 40,
            child: ListView(
              scrollDirection: Axis.horizontal,
              children: _categories
                  .map(
                    (cat) => Padding(
                      padding: const EdgeInsets.only(right: 8),
                      child: ChoiceChip(
                        label: Text(cat),
                        selected: _selectedCategory == cat,
                        onSelected: (_) =>
                            setState(() => _selectedCategory = cat),
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 6,
            children: visibleRegions.map((entry) {
              final m = entry.key;
              final count = allExercises
                  .where((ex) => _matchesMuscle(ex, m))
                  .length;
              final selected = _selectedMuscles.contains(m);
              return FilterChip(
                label: Text('${m.replaceAll('-', ' ')} ($count)'),
                selected: selected,
                onSelected: (_) => _toggleMuscle(m),
              );
            }).toList(),
          ),
          if (_selectedMuscles.isNotEmpty) ...<Widget>[
            const SizedBox(height: 12),
            SegmentedButton<bool>(
              segments: const <ButtonSegment<bool>>[
                ButtonSegment<bool>(value: true, label: Text('All of them')),
                ButtonSegment<bool>(value: false, label: Text('Any of them')),
              ],
              selected: <bool>{_matchAll},
              onSelectionChanged: (s) => setState(() => _matchAll = s.first),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () => _buildSession(matching),
                    icon: const Icon(Icons.auto_awesome_outlined),
                    label: const Text('Build a session'),
                  ),
                ),
                const SizedBox(width: 8),
                FilterChip(
                  avatar: const Icon(Icons.grid_view, size: 16),
                  label: const Text('Cards'),
                  selected: _cardsView,
                  onSelected: (v) => setState(() => _cardsView = v),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Expanded(
                  child: Text(
                    'Exercises for ${_selectedMuscles.map((e) => e.replaceAll('-', ' ')).join(' + ')}',
                    style: theme.textTheme.titleSmall,
                  ),
                ),
                TextButton(
                  onPressed: () => setState(_selectedMuscles.clear),
                  child: const Text('Clear selection'),
                ),
              ],
            ),
            TextField(
              decoration: InputDecoration(
                hintText: 'Search ${matching.length} exercises...',
                prefixIcon: const Icon(Icons.search),
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _search = v),
            ),
            const SizedBox(height: 8),
            if (_cardsView)
              GridView.builder(
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: matching.take(40).length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 10,
                  crossAxisSpacing: 10,
                  childAspectRatio: 0.92,
                ),
                itemBuilder: (_, idx) {
                  final ex = matching[idx];
                  final isPrimary = _isPrimaryMatch(ex);
                  return Card(
                    child: InkWell(
                      borderRadius: BorderRadius.circular(12),
                      onTap: () => showExerciseDetailSheet(
                        context,
                        widget.controller,
                        ex,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(10),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: <Widget>[
                                ExerciseStillThumbnail(
                                  exerciseId: ex.id,
                                  mediaService: widget.controller.mediaService,
                                  serverUrl: widget
                                      .controller
                                      .serverConnection
                                      ?.serverUrl,
                                ),
                                TextButton(
                                  onPressed: () => showAddToPlanSheet(
                                    context,
                                    widget.controller,
                                    ex,
                                  ),
                                  child: const Text(': Plan'),
                                ),
                              ],
                            ),
                            const Spacer(),
                            Text(
                              ex.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: theme.textTheme.titleSmall,
                            ),
                            const SizedBox(height: 4),
                            Text(
                              isPrimary ? 'Primary target' : 'Also trains',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: isPrimary
                                    ? colorScheme.primary
                                    : colorScheme.onSurfaceVariant,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              )
            else
              ...matching.take(40).map((ex) {
                final isPrimary = _isPrimaryMatch(ex);
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    leading: ExerciseStillThumbnail(
                      exerciseId: ex.id,
                      mediaService: widget.controller.mediaService,
                      serverUrl: widget.controller.serverConnection?.serverUrl,
                    ),
                    title: Text(ex.name),
                    subtitle: Text(
                      '${isPrimary ? 'Primary target' : 'Also trains'} · ${ex.equipment}',
                    ),
                    trailing: TextButton(
                      onPressed: () =>
                          showAddToPlanSheet(context, widget.controller, ex),
                      child: const Text(': Plan'),
                    ),
                    onTap: () =>
                        showExerciseDetailSheet(context, widget.controller, ex),
                  ),
                );
              }),
          ],
        ],
      ),
    );
  }
}
