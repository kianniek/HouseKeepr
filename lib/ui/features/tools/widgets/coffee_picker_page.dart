import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:housekeepr/models/coffee_recipe.dart';
import 'package:housekeepr/services/app_haptics.dart';
import 'package:housekeepr/services/coffee_firebase_service.dart';
import 'package:housekeepr/services/widget_service.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'coffee_picker/coffee_picker_card.dart';
import 'coffee_picker/coffee_recipe_details.dart';
import 'coffee_picker/coffee_recipe_editor_dialog.dart';

const _spinDuration = Duration(milliseconds: 550);

class CoffeePickerPage extends StatefulWidget {
  final String? recipeId;
  final String? householdId;

  const CoffeePickerPage({super.key, this.recipeId, this.householdId});

  @override
  State<CoffeePickerPage> createState() => _CoffeePickerPageState();
}

class _CoffeePickerPageState extends State<CoffeePickerPage> {
  static const _savedRecipesKey = 'coffee_custom_recipes';
  late final List<CoffeeRecipe> _recipes = [...CoffeeRegistry.recipes];
  CoffeeFirebaseService? get _firebaseService => widget.householdId == null
      ? null
      : CoffeeFirebaseService(householdId: widget.householdId!);
  final Set<String> _customRecipeIds = {};
  late CoffeeRecipe _recipe;
  bool _spinning = false;
  int _yield = 240;
  Timer? _timer;
  int? _activeStep;
  int _remaining = 0;
  final Set<int> _completedSteps = {};

  @override
  void initState() {
    super.initState();
    _recipe = CoffeeRegistry.byId(widget.recipeId ?? 'latte');
    _loadRecipes();
  }

  Future<void> _loadRecipes() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_savedRecipesKey);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final saved = decoded
              .whereType<Map>()
              .map(
                (map) => CoffeeRecipe.fromMap(Map<String, dynamic>.from(map)),
              )
              .where(
                (recipe) => recipe.id.isNotEmpty && recipe.layers.isNotEmpty,
              );
          _mergeRecipes(saved);
        }
      } on FormatException {
        debugPrint('CoffeePickerPage: saved recipes were invalid JSON');
      }
    }

    try {
      final firebaseService = _firebaseService;
      if (firebaseService != null) {
        final cloudRecipes = await firebaseService.getCustomRecipes();
        _mergeRecipes(cloudRecipes);
        await _saveCustomRecipes();
      }
      if (mounted) {
        await WidgetService.instance.updateCoffeeWidget(
          _recipe,
          availableRecipes: _recipes,
        );
      }
    } catch (error, stackTrace) {
      debugPrint('CoffeePickerPage: cloud recipes unavailable: $error');
      debugPrint('$stackTrace');
    }
  }

  void _mergeRecipes(Iterable<CoffeeRecipe> recipes) {
    if (!mounted) return;
    setState(() {
      for (final recipe in recipes) {
        _customRecipeIds.add(recipe.id);
        final index = _recipes.indexWhere((item) => item.id == recipe.id);
        if (index == -1) {
          _recipes.add(recipe);
        } else {
          _recipes[index] = recipe;
        }
        if (recipe.id == widget.recipeId) _recipe = recipe;
      }
      _yield = _recipe.defaultYieldMl;
    });
  }

  Future<void> _saveCustomRecipes() async {
    final prefs = await SharedPreferences.getInstance();
    final recipes = _recipes
        .where((recipe) => _customRecipeIds.contains(recipe.id))
        .map((recipe) => recipe.toMap())
        .toList();
    await prefs.setString(_savedRecipesKey, jsonEncode(recipes));
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  void _spin() {
    if (_spinning) return;
    AppHaptics.instance.tick();
    setState(() => _spinning = true);
    Future<void>.delayed(_spinDuration, () {
      if (!mounted) return;
      AppHaptics.instance.confirm();
      _timer?.cancel();
      setState(() {
        _recipe = _recipes[Random().nextInt(_recipes.length)];
        _spinning = false;
        _yield = _recipe.defaultYieldMl;
        _activeStep = null;
        _remaining = 0;
        _completedSteps.clear();
      });
      WidgetService.instance.updateCoffeeWidget(
        _recipe,
        availableRecipes: _recipes,
      );
    });
  }

  Future<void> _chooseRecipe() async {
    final selected = await showModalBottomSheet<CoffeeRecipe>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: ListView(
          shrinkWrap: true,
          children: [
            const ListTile(
              title: Text(
                'Coffee recipes',
                style: TextStyle(fontWeight: FontWeight.w800),
              ),
            ),
            ..._recipes.map(
              (recipe) => ListTile(
                leading: Icon(
                  recipe.id == _recipe.id
                      ? Icons.radio_button_checked
                      : Icons.radio_button_unchecked,
                ),
                title: Text(recipe.displayName),
                subtitle: Text(recipe.description),
                onTap: () => Navigator.pop(context, recipe),
              ),
            ),
          ],
        ),
      ),
    );
    if (!mounted || selected == null) return;
    _timer?.cancel();
    setState(() {
      _recipe = selected;
      _yield = selected.defaultYieldMl;
      _activeStep = null;
      _remaining = 0;
      _completedSteps.clear();
    });
    await WidgetService.instance.updateCoffeeWidget(
      selected,
      availableRecipes: _recipes,
    );
  }

  Future<void> _editRecipe() async {
    final result = await showDialog<CoffeeRecipeDraft>(
      context: context,
      builder: (context) => CoffeeRecipeEditorDialog(
        title: 'Edit ${_recipe.displayName}',
        initialName: _recipe.displayName,
        initialDescription: _recipe.description,
        initialYield: _recipe.defaultYieldMl,
        initialLayers: _recipe.layers,
        initialBrewSteps: _recipe.brewSteps,
        showYield: true,
      ),
    );
    if (!mounted || result == null) return;

    final updated = CoffeeRecipe(
      id: _recipe.id,
      displayName: result.name,
      description: result.description,
      layers: result.layers,
      brewSteps: result.brewSteps,
      defaultYieldMl: result.defaultYield,
    );
    final index = _recipes.indexWhere((recipe) => recipe.id == _recipe.id);
    if (index < 0) return;
    _timer?.cancel();
    setState(() {
      _recipes[index] = updated;
      _customRecipeIds.add(updated.id);
      _recipe = updated;
      _yield = updated.defaultYieldMl;
      _activeStep = null;
      _remaining = 0;
    });
    try {
      await _firebaseService?.saveRecipe(updated);
    } catch (error, stackTrace) {
      debugPrint('CoffeePickerPage: failed to save edited recipe: $error');
      debugPrint('$stackTrace');
    }
    await WidgetService.instance.updateCoffeeWidget(
      updated,
      availableRecipes: _recipes,
    );
    await _saveCustomRecipes();
  }

  Future<void> _createRecipe() async {
    final result = await showDialog<CoffeeRecipeDraft>(
      context: context,
      builder: (context) => const CoffeeRecipeEditorDialog(
        title: 'Create coffee recipe',
        showYield: true,
      ),
    );
    if (!mounted || result == null || result.name.isEmpty) return;
    final name = result.name;
    var id = name.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]+'), '-');
    id = id.replaceAll(RegExp(r'^-+|-+$'), '');
    if (id.isEmpty) {
      id = 'custom-coffee';
    }
    if (_recipes.any((recipe) => recipe.id == id)) {
      id = '$id-${DateTime.now().millisecondsSinceEpoch}';
    }
    final recipe = CoffeeRecipe(
      id: id,
      displayName: name,
      description: result.description.isEmpty
          ? 'A custom coffee recipe.'
          : result.description,
      layers: result.layers,
      brewSteps: result.brewSteps,
      defaultYieldMl: result.defaultYield,
    );
    _timer?.cancel();
    setState(() {
      _recipes.add(recipe);
      _customRecipeIds.add(recipe.id);
      _recipe = recipe;
      _yield = recipe.defaultYieldMl;
      _activeStep = null;
      _remaining = 0;
    });
    try {
      await _firebaseService?.saveRecipe(recipe);
    } catch (error, stackTrace) {
      debugPrint('CoffeePickerPage: failed to save new recipe: $error');
      debugPrint('$stackTrace');
    }
    await WidgetService.instance.updateCoffeeWidget(
      recipe,
      availableRecipes: _recipes,
    );
    await _saveCustomRecipes();
  }

  void _startTimer(BrewStep step) {
    _timer?.cancel();
    setState(() {
      _activeStep = step.index;
      _remaining = step.durationSeconds ?? 0;
    });
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      if (!mounted || _remaining <= 0) {
        timer.cancel();
        if (mounted) setState(() => _remaining = 0);
        return;
      }
      setState(
        () => _remaining = (_remaining - 1).clamp(0, step.durationSeconds ?? 0),
      );
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final stepCount = _recipe.brewSteps.length;

    return Scaffold(
      backgroundColor: theme.scaffoldBackgroundColor,
      appBar: AppBar(
        title: const Text('Coffee Picker'),
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: scheme.outlineVariant),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ActionChip(
              avatar: Icon(Icons.refresh, size: 16, color: scheme.onSurface),
              label: const Text('Pick another'),
              backgroundColor: scheme.surfaceContainerHigh,
              side: BorderSide(color: scheme.outlineVariant),
              shape: const StadiumBorder(),
              labelStyle: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSurface,
                fontWeight: FontWeight.w600,
              ),
              onPressed: _spin,
            ),
          ),
        ],
      ),
      body: ListView(
        padding: EdgeInsets.fromLTRB(
          16,
          16,
          16,
          32 + MediaQuery.paddingOf(context).bottom,
        ),
        children: [
          CoffeePickerCard(
            recipe: _recipe,
            yieldMl: _yield,
            spinning: _spinning,
            spinDuration: _spinDuration,
            onSpin: _spin,
            onEdit: _editRecipe,
            showResult: widget.recipeId != null,
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: OutlinedButton.icon(
                  onPressed: _chooseRecipe,
                  icon: const Icon(Icons.menu_book_outlined, size: 18),
                  label: const Text('All recipes'),
                  style: OutlinedButton.styleFrom(
                    backgroundColor: scheme.surfaceContainerLow,
                    foregroundColor: scheme.onSurface,
                    side: BorderSide(color: scheme.outlineVariant),
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: FilledButton.icon(
                  onPressed: _createRecipe,
                  icon: const Icon(Icons.add, size: 18),
                  label: const Text('Create recipe'),
                  style: FilledButton.styleFrom(
                    backgroundColor: scheme.primary,
                    foregroundColor: scheme.onPrimary,
                    shape: const StadiumBorder(),
                    padding: const EdgeInsets.symmetric(vertical: 14),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          CoffeeYieldControl(
            value: _yield,
            onChanged: (value) =>
                setState(() => _yield = value.clamp(120, 480)),
          ),
          const SizedBox(height: 20),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 4),
            child: Row(
              children: [
                Text(
                  'Brew guide',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    '$stepCount ${stepCount == 1 ? 'step' : 'steps'}',
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: scheme.onSecondaryContainer,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 10),
          if (_recipe.brewSteps.isEmpty)
            Text(
              'A quick pour-and-serve recipe. Adjust the yield above as needed.',
              style: TextStyle(color: scheme.onSurfaceVariant),
            )
          else
            ..._recipe.brewSteps.map(
              (step) => CoffeeStepTile(
                step: step,
                active: _activeStep == step.index,
                completed: _completedSteps.contains(step.index),
                remaining: _remaining,
                onStart: step.durationSeconds == null
                    ? null
                    : () => _startTimer(step),
                onToggleComplete: () {
                  setState(() {
                    if (!_completedSteps.add(step.index)) {
                      _completedSteps.remove(step.index);
                    }
                  });
                },
              ),
            ),
        ],
      ),
    );
  }
}
