import 'dart:async';

import 'package:flutter/material.dart';

import '../ai/nutrition_estimator.dart';
import '../ml/nutrition_catalog.dart';
import '../models/meal_log.dart';
import '../models/meal_type.dart';
import '../models/nutrition_food.dart';
import 'nutrition_autofill_helper.dart';

/// Modal sheet for manually logging a food from [NutritionCatalog] or
/// entering one-off custom calories and macros.
class ManualFoodAddSheet extends StatefulWidget {
  const ManualFoodAddSheet({
    super.key,
    required this.catalog,
    required this.initialMealType,
    this.targetDate,
    this.favoriteFoodIds = const <String>[],
    this.recentFoodIds = const <String>[],
    this.loggedToday = const <MealLog>[],
    this.onToggleFavorite,
    this.onSaveCustomFood,
    this.estimator,
    this.isAiModelReady = false,
    this.onOpenAiModelManager,
    this.onSnapFood,
    this.initialLog,
    this.initialEstimate,
    this.initialCustomQuery,
  });

  final NutritionCatalog catalog;
  final MealType initialMealType;
  final DateTime? targetDate;
  final List<String> favoriteFoodIds;
  final List<String> recentFoodIds;
  final List<MealLog> loggedToday;
  final ValueChanged<String>? onToggleFavorite;
  final ValueChanged<NutritionFood>? onSaveCustomFood;
  final NutritionEstimator? estimator;
  final bool isAiModelReady;
  final VoidCallback? onOpenAiModelManager;
  final VoidCallback? onSnapFood;
  final MealLog? initialLog;
  final NutritionEstimate? initialEstimate;
  final String? initialCustomQuery;

  @override
  State<ManualFoodAddSheet> createState() => _ManualFoodAddSheetState();
}

class _ManualFoodAddSheetState extends State<ManualFoodAddSheet> {
  late MealType _selectedMealType;
  NutritionFood? _selectedFood;
  bool _isCustomMode = false;
  bool _saveToCatalog = true;
  bool _isEstimating = false;
  NutritionEstimate? _lastEstimate;
  bool _isCustomGramsAutoFilled = false;
  bool _isCustomKcalAutoFilled = false;
  bool _isCustomProteinAutoFilled = false;
  bool _isCustomCarbsAutoFilled = false;
  bool _isCustomFatAutoFilled = false;
  late Set<String> _favoriteIds;
  String? _validationError;

  late NutritionCatalog _catalog;
  late NutritionEstimator _estimator;
  late final TextEditingController _searchController;
  late final FocusNode _searchFocusNode;
  late final TextEditingController _gramsController;
  late final TextEditingController _customGramsController;
  late final TextEditingController _customNameController;
  late final TextEditingController _customKcalController;
  late final TextEditingController _customProteinController;
  late final TextEditingController _customCarbsController;
  late final TextEditingController _customFatController;

  @override
  void initState() {
    super.initState();
    _selectedMealType = widget.initialMealType;
    _favoriteIds = widget.favoriteFoodIds.toSet();
    _catalog = widget.catalog;
    _estimator =
        widget.estimator ?? HybridNutritionEstimator(catalog: _catalog);
    _searchController = TextEditingController();
    _searchFocusNode = FocusNode()..addListener(_onSearchFocusChanged);
    _gramsController = TextEditingController(text: '100');
    _customGramsController = TextEditingController();
    _customNameController = TextEditingController();
    _customKcalController = TextEditingController();
    _customProteinController = TextEditingController();
    _customCarbsController = TextEditingController();
    _customFatController = TextEditingController();

    if (widget.initialLog != null) {
      final log = widget.initialLog!;
      _isCustomMode = true;
      _saveToCatalog = false;
      _selectedMealType = log.mealType;
      _customNameController.text = log.foodName;
      _customGramsController.text = _formatNumber(log.servingGrams);
      _customKcalController.text = _formatNumber(log.kcal);
      _customProteinController.text = _formatNumber(log.proteinGrams);
      _customCarbsController.text = _formatNumber(log.carbsGrams);
      _customFatController.text = _formatNumber(log.fatGrams);
      _lastEstimate = widget.initialEstimate ?? _estimateFromLog(log);
    } else if (widget.initialCustomQuery != null) {
      _isCustomMode = true;
      _customNameController.text = widget.initialCustomQuery!.trim();
    } else if (_catalog.foods.isEmpty) {
      _isCustomMode = true;
    }
  }

  NutritionEstimate? _estimateFromLog(MealLog log) {
    final rawSource = log.estimationSource;
    final NutritionEstimateSource? source;
    if (rawSource == NutritionEstimateSource.onDeviceLlm.name) {
      source = NutritionEstimateSource.onDeviceLlm;
    } else if (rawSource == NutritionEstimateSource.localCatalog.name) {
      source = NutritionEstimateSource.localCatalog;
    } else {
      source = null;
    }
    if (source == null) return null;
    final matchedFood = log.foodId != null
        ? _catalog.findById(log.foodId!)
        : null;
    return NutritionEstimate(
      servingGrams: log.servingGrams,
      kcal: log.kcal,
      proteinGrams: log.proteinGrams,
      carbsGrams: log.carbsGrams,
      fatGrams: log.fatGrams,
      source: source,
      matchedFoodName: matchedFood?.name ?? log.foodName,
      matchedFood: matchedFood,
    );
  }

  void _onSearchFocusChanged() {
    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _searchFocusNode.removeListener(_onSearchFocusChanged);
    _searchFocusNode.dispose();
    _searchController.dispose();
    _gramsController.dispose();
    _customGramsController.dispose();
    _customNameController.dispose();
    _customKcalController.dispose();
    _customProteinController.dispose();
    _customCarbsController.dispose();
    _customFatController.dispose();
    super.dispose();
  }

  String _formatNumber(double value) {
    if (!value.isFinite) return '0';
    if ((value - value.roundToDouble()).abs() < 0.05) {
      return value.round().toString();
    }
    return value.toStringAsFixed(1);
  }

  double? _parsePositiveDouble(String raw) {
    final parsed = double.tryParse(raw.trim().replaceAll(',', '.'));
    if (parsed == null || !parsed.isFinite || parsed <= 0) return null;
    return parsed;
  }

  double _parseNonNegativeOrZero(String raw) {
    final parsed = double.tryParse(raw.trim().replaceAll(',', '.'));
    if (parsed == null || !parsed.isFinite || parsed < 0) return 0.0;
    return parsed;
  }

  void _selectFood(NutritionFood food) {
    setState(() {
      _selectedFood = food;
      _gramsController.text = _formatNumber(food.defaultServingGrams);
      _validationError = null;
      _searchController.clear();
    });
    _searchFocusNode.unfocus();
  }

  Future<void> _runAutoFill() async {
    if (_isEstimating) return;
    if (_customNameController.text.trim().isEmpty) {
      setState(() {
        _validationError = 'Enter a food name first to auto-fill.';
      });
      return;
    }
    setState(() {
      _isEstimating = true;
      _validationError = null;
    });
    final willFillGrams =
        _isCustomGramsAutoFilled || _customGramsController.text.trim().isEmpty;
    final willFillKcal =
        _isCustomKcalAutoFilled || _customKcalController.text.trim().isEmpty;
    final willFillProtein =
        _isCustomProteinAutoFilled ||
        _customProteinController.text.trim().isEmpty;
    final willFillCarbs =
        _isCustomCarbsAutoFilled || _customCarbsController.text.trim().isEmpty;
    final willFillFat =
        _isCustomFatAutoFilled || _customFatController.text.trim().isEmpty;
    try {
      final estimate = await NutritionAutoFillHelper.fillEmptyFields(
        estimator: _estimator,
        nameController: _customNameController,
        gramsController: _customGramsController,
        kcalController: _customKcalController,
        proteinController: _customProteinController,
        carbsController: _customCarbsController,
        fatController: _customFatController,
        allowOverwriteGrams: _isCustomGramsAutoFilled,
        allowOverwriteKcal: _isCustomKcalAutoFilled,
        allowOverwriteProtein: _isCustomProteinAutoFilled,
        allowOverwriteCarbs: _isCustomCarbsAutoFilled,
        allowOverwriteFat: _isCustomFatAutoFilled,
      );
      if (!mounted) return;
      setState(() {
        _lastEstimate = estimate;
        if (estimate != null) {
          if (willFillGrams) _isCustomGramsAutoFilled = true;
          if (willFillKcal) _isCustomKcalAutoFilled = true;
          if (willFillProtein) _isCustomProteinAutoFilled = true;
          if (willFillCarbs) _isCustomCarbsAutoFilled = true;
          if (willFillFat) _isCustomFatAutoFilled = true;
        }
        _isEstimating = false;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isEstimating = false;
      });
    }
  }

  bool _looksLikeMealDescription(String query) {
    final trimmed = query.trim();
    if (trimmed.isEmpty) return false;
    return RegExp(
      r'(\d+\s*(?:kg|g|gr|gram|grams|ml|l|x)\b|\s(?:and|with|en|met|\+|&)\s|,)',
      caseSensitive: false,
    ).hasMatch(trimmed);
  }

  Future<void> _estimateQueryWithAi(String query) async {
    setState(() {
      _isCustomMode = true;
      _validationError = null;
      _customNameController.text = query.trim();
      _customGramsController.clear();
      _customKcalController.clear();
      _customProteinController.clear();
      _customCarbsController.clear();
      _customFatController.clear();
      _isCustomGramsAutoFilled = false;
      _isCustomKcalAutoFilled = false;
      _isCustomProteinAutoFilled = false;
      _isCustomCarbsAutoFilled = false;
      _isCustomFatAutoFilled = false;
      _lastEstimate = null;
    });
    await _runAutoFill();
  }

  DateTime _resolveLoggedAt() {
    final now = DateTime.now();
    final target = widget.targetDate?.toLocal();
    if (target == null ||
        (target.year == now.year &&
            target.month == now.month &&
            target.day == now.day)) {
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

  void _confirm() {
    final grams = _parsePositiveDouble(
      _isCustomMode ? _customGramsController.text : _gramsController.text,
    );
    if (grams == null) {
      setState(() {
        _validationError = 'Enter a serving size greater than 0 g.';
      });
      return;
    }

    final loggedAt = _resolveLoggedAt();
    if (_isCustomMode) {
      final name = _customNameController.text.trim();
      if (name.isEmpty) {
        setState(() {
          _validationError = 'Enter a food name.';
        });
        return;
      }
      final kcal = double.tryParse(
        _customKcalController.text.trim().replaceAll(',', '.'),
      );
      if (kcal == null || !kcal.isFinite || kcal < 0) {
        setState(() {
          _validationError = 'Enter valid calories (0 or greater).';
        });
        return;
      }
      final protein = _parseNonNegativeOrZero(_customProteinController.text);
      final carbs = _parseNonNegativeOrZero(_customCarbsController.text);
      final fat = _parseNonNegativeOrZero(_customFatController.text);
      String? customFoodId;
      if (_saveToCatalog && widget.onSaveCustomFood != null) {
        final slug = name
            .toLowerCase()
            .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
            .replaceAll(RegExp(r'^_+|_+$'), '');
        customFoodId =
            'custom_${slug.isEmpty ? 'food' : slug}_${DateTime.now().millisecondsSinceEpoch}';
        final factor = 100.0 / grams;
        widget.onSaveCustomFood!(
          NutritionFood(
            id: customFoodId,
            name: name,
            category: 'custom',
            kcalPer100g: kcal * factor,
            proteinPer100g: protein * factor,
            carbsPer100g: carbs * factor,
            fatPer100g: fat * factor,
            defaultServingGrams: grams,
            servingLabel: '${grams.round()} g',
          ),
        );
      }
      final initialLog = widget.initialLog;
      if (initialLog != null) {
        final updatedRawNote = name != initialLog.foodName
            ? name
            : initialLog.rawNoteText;
        final source = _lastEstimate?.source.name ?? 'manual';
        Navigator.of(context).pop(
          initialLog.copyWith(
            foodName: name,
            mealType: _selectedMealType,
            servingGrams: grams,
            kcal: kcal,
            proteinGrams: protein,
            carbsGrams: carbs,
            fatGrams: fat,
            rawNoteText: updatedRawNote,
            estimationSource: source,
          ),
        );
        return;
      }

      Navigator.of(context).pop(
        MealLog.create(
          foodName: name,
          foodId: customFoodId,
          mealType: _selectedMealType,
          servingGrams: grams,
          kcal: kcal,
          proteinGrams: protein,
          carbsGrams: carbs,
          fatGrams: fat,
          loggedAt: loggedAt,
          rawNoteText: widget.initialCustomQuery?.trim(),
          estimationSource: _lastEstimate?.source.name ?? 'manual',
        ),
      );
      return;
    }

    final selected = _selectedFood;
    if (selected == null) {
      setState(() {
        _validationError = 'Select a food from the catalog or use Custom.';
      });
      return;
    }

    Navigator.of(context).pop(
      MealLog.fromNutritionFood(
        food: selected,
        mealType: _selectedMealType,
        servingGrams: grams,
        loggedAt: loggedAt,
      ),
    );
  }

  Future<void> _editCatalogItem(NutritionFood food) async {
    final updated = await showDialog<NutritionFood>(
      context: context,
      builder: (_) => _EditCatalogItemDialog(food: food),
    );

    if (updated == null || !mounted) return;
    widget.onSaveCustomFood?.call(updated);
    setState(() {
      _catalog = _catalog.mergeFoods(<NutritionFood>[updated]);
      if (widget.estimator == null) {
        _estimator = HybridNutritionEstimator(catalog: _catalog);
      }
      if (_selectedFood?.id == updated.id) {
        _selectedFood = updated;
        _gramsController.text = _formatNumber(updated.defaultServingGrams);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final bottomPadding = MediaQuery.paddingOf(context).bottom;

    final searchQuery = _searchController.text.trim();
    final isSearching = searchQuery.isNotEmpty;
    final showSearchDropdown = _searchFocusNode.hasFocus || isSearching;
    final favoriteFoods = _favoriteIds
        .map(_catalog.findById)
        .whereType<NutritionFood>()
        .toList();
    final recentFoods = widget.recentFoodIds
        .map(_catalog.findById)
        .whereType<NutritionFood>()
        .toList();
    final quickPickFoods = <NutritionFood>[
      ...recentFoods,
      ...favoriteFoods.where(
        (fav) => !recentFoods.any((recent) => recent.id == fav.id),
      ),
    ];
    final results = isSearching
        ? _catalog.search(searchQuery, limit: 25)
        : quickPickFoods;
    final grams = _parsePositiveDouble(_gramsController.text) ?? 0.0;
    final selectedMacros = _selectedFood?.macrosForGrams(grams);

    return SafeArea(
      child: Padding(
        padding: EdgeInsets.only(bottom: bottomInset),
        child: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + bottomPadding),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    widget.initialLog != null
                        ? 'Edit Meal'
                        : 'Add Food Manually',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Cancel',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              if (widget.initialLog == null) ...<Widget>[
                const SizedBox(height: 10),
                SegmentedButton<bool>(
                  segments: const <ButtonSegment<bool>>[
                    ButtonSegment<bool>(
                      value: false,
                      icon: Icon(Icons.menu_book_rounded),
                      label: Text('Catalog'),
                    ),
                    ButtonSegment<bool>(
                      value: true,
                      icon: Icon(Icons.edit_note_rounded),
                      label: Text('Custom'),
                    ),
                  ],
                  selected: <bool>{_isCustomMode},
                  onSelectionChanged: (selection) {
                    setState(() {
                      _isCustomMode = selection.first;
                      _validationError = null;
                    });
                  },
                ),
              ],
              const SizedBox(height: 14),
              if (!_isCustomMode) ...<Widget>[
                TextField(
                  controller: _searchController,
                  focusNode: _searchFocusNode,
                  decoration: InputDecoration(
                    hintText: 'Search foods (e.g. oatmeal, salmon, rice)...',
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                    isDense: true,
                    suffixIcon: _searchController.text.isEmpty
                        ? null
                        : IconButton(
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchController.clear();
                              setState(() {});
                            },
                          ),
                  ),
                  onChanged: (_) => setState(() {}),
                ),
                if (isSearching &&
                    (results.isEmpty ||
                        _looksLikeMealDescription(
                          _searchController.text,
                        ))) ...<Widget>[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: OutlinedButton.icon(
                      onPressed: () =>
                          _estimateQueryWithAi(_searchController.text),
                      icon: const Icon(Icons.auto_awesome_rounded, size: 18),
                      label: Text(
                        'Estimate "${_searchController.text.trim()}" with AI',
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ],
                if (showSearchDropdown) ...<Widget>[
                  const SizedBox(height: 8),
                  ConstrainedBox(
                    constraints: const BoxConstraints(maxHeight: 220),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        border: Border.all(color: colorScheme.outlineVariant),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: results.isEmpty
                          ? Center(
                              child: Padding(
                                padding: const EdgeInsets.all(16),
                                child: Text(
                                  isSearching
                                      ? 'No matching foods found.'
                                      : 'Start typing to search foods...',
                                ),
                              ),
                            )
                          : Column(
                              mainAxisSize: MainAxisSize.min,
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: <Widget>[
                                if (!isSearching)
                                  Padding(
                                    padding: const EdgeInsets.fromLTRB(
                                      12,
                                      8,
                                      12,
                                      4,
                                    ),
                                    child: Text(
                                      recentFoods.isNotEmpty &&
                                              favoriteFoods.isNotEmpty
                                          ? 'Recent & Favorites'
                                          : recentFoods.isNotEmpty
                                          ? 'Recent'
                                          : 'Favorites',
                                      style: theme.textTheme.labelSmall
                                          ?.copyWith(
                                            color: colorScheme.onSurfaceVariant,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                Flexible(
                                  child: ListView.separated(
                                    shrinkWrap: true,
                                    itemCount: results.length,
                                    separatorBuilder: (_, _) =>
                                        const Divider(height: 1),
                                    itemBuilder: (context, index) {
                                      final food = results[index];
                                      final isSelected =
                                          _selectedFood?.id == food.id;
                                      final isFavorite = _favoriteIds.contains(
                                        food.id,
                                      );
                                      return ListTile(
                                        dense: true,
                                        selected: isSelected,
                                        title: Text(food.name),
                                        subtitle: Text(
                                          '${food.servingLabel} · '
                                          '${food.defaultServingMacros.kcal.round()} kcal',
                                        ),
                                        trailing: Row(
                                          mainAxisSize: MainAxisSize.min,
                                          children: <Widget>[
                                            if (widget.onSaveCustomFood != null)
                                              IconButton(
                                                tooltip: 'Edit catalog item',
                                                visualDensity:
                                                    VisualDensity.compact,
                                                icon: Icon(
                                                  Icons.edit_outlined,
                                                  size: 18,
                                                  color: colorScheme
                                                      .onSurfaceVariant,
                                                ),
                                                onPressed: () => unawaited(
                                                  _editCatalogItem(food),
                                                ),
                                              ),
                                            if (widget.onToggleFavorite !=
                                                    null &&
                                                food.id.isNotEmpty)
                                              IconButton(
                                                tooltip: isFavorite
                                                    ? 'Remove favorite'
                                                    : 'Add favorite',
                                                icon: Icon(
                                                  isFavorite
                                                      ? Icons.star_rounded
                                                      : Icons
                                                            .star_border_rounded,
                                                  color: isFavorite
                                                      ? colorScheme.primary
                                                      : colorScheme
                                                            .onSurfaceVariant,
                                                ),
                                                onPressed: () {
                                                  setState(() {
                                                    if (isFavorite) {
                                                      _favoriteIds.remove(
                                                        food.id,
                                                      );
                                                    } else {
                                                      _favoriteIds.add(food.id);
                                                    }
                                                  });
                                                  widget.onToggleFavorite!(
                                                    food.id,
                                                  );
                                                },
                                              ),
                                            if (isSelected)
                                              Icon(
                                                Icons.check_circle,
                                                color: colorScheme.primary,
                                              ),
                                          ],
                                        ),
                                        onTap: () => _selectFood(food),
                                      );
                                    },
                                  ),
                                ),
                              ],
                            ),
                    ),
                  ),
                ],
                if (_selectedFood != null &&
                    selectedMacros != null) ...<Widget>[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerHighest,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                _selectedFood!.name,
                                style: theme.textTheme.titleSmall?.copyWith(
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            Text(
                              '${selectedMacros.kcal.round()} kcal',
                              style: theme.textTheme.titleSmall?.copyWith(
                                color: colorScheme.primary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 4),
                        Text(
                          'Protein ${selectedMacros.proteinGrams.toStringAsFixed(1)} g · '
                          'Carbs ${selectedMacros.carbsGrams.toStringAsFixed(1)} g · '
                          'Fat ${selectedMacros.fatGrams.toStringAsFixed(1)} g',
                          style: theme.textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: _gramsController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Serving size (g)',
                      border: OutlineInputBorder(),
                      suffixText: 'g',
                    ),
                    onChanged: (_) => setState(() => _validationError = null),
                  ),
                  const SizedBox(height: 8),
                  Wrap(
                    spacing: 6,
                    runSpacing: 6,
                    children: <Widget>[
                      for (final mult in const <double>[0.5, 1.0, 1.5, 2.0])
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            '${mult == mult.roundToDouble() ? mult.round() : mult}×',
                          ),
                          onPressed: () {
                            final g = _selectedFood!.defaultServingGrams * mult;
                            setState(() {
                              _gramsController.text = _formatNumber(g);
                              _validationError = null;
                            });
                          },
                        ),
                      for (final preset in const <(String, double)>[
                        ('1 tbsp (15g)', 15.0),
                        ('1 cup (240g)', 240.0),
                        ('1 bowl (300g)', 300.0),
                      ])
                        ActionChip(
                          visualDensity: VisualDensity.compact,
                          label: Text(preset.$1),
                          onPressed: () {
                            setState(() {
                              _gramsController.text = _formatNumber(preset.$2);
                              _validationError = null;
                            });
                          },
                        ),
                    ],
                  ),
                ],
              ] else ...<Widget>[
                TextField(
                  controller: _customNameController,
                  textCapitalization: TextCapitalization.sentences,
                  decoration: const InputDecoration(
                    labelText: 'Food name',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() => _validationError = null),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _customGramsController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Serving (g)',
                    hintText: 'Auto',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() {
                    _isCustomGramsAutoFilled = false;
                    _validationError = null;
                  }),
                ),
                const SizedBox(height: 12),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _isEstimating ? null : _runAutoFill,
                        icon: _isEstimating
                            ? const SizedBox(
                                width: 16,
                                height: 16,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2,
                                ),
                              )
                            : const Icon(Icons.auto_awesome_rounded, size: 18),
                        label: Text(
                          _isEstimating ? 'Estimating...' : 'Auto-fill',
                        ),
                      ),
                    ),
                    if (widget.onSnapFood != null) ...<Widget>[
                      const SizedBox(width: 10),
                      Expanded(
                        child: OutlinedButton.icon(
                          onPressed: _isEstimating ? null : widget.onSnapFood,
                          icon: const Icon(Icons.camera_alt_rounded, size: 18),
                          label: const Text('Snap Food'),
                        ),
                      ),
                    ],
                  ],
                ),
                if (_lastEstimate != null) ...<Widget>[
                  const SizedBox(height: 8),
                  Align(
                    alignment: Alignment.centerLeft,
                    child: NutritionAutoFillSourceChip(
                      estimate: _lastEstimate!,
                      isAiModelReady: widget.isAiModelReady,
                      onOpenAiModelManager: widget.onOpenAiModelManager,
                    ),
                  ),
                ],
                const SizedBox(height: 12),
                TextField(
                  controller: _customKcalController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Calories (kcal)',
                    hintText: '0',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => setState(() {
                    _isCustomKcalAutoFilled = false;
                    _validationError = null;
                  }),
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _customProteinController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Protein (g)',
                    hintText: '0',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => _isCustomProteinAutoFilled = false,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _customCarbsController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Carbs (g)',
                    hintText: '0',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => _isCustomCarbsAutoFilled = false,
                ),
                const SizedBox(height: 10),
                TextField(
                  controller: _customFatController,
                  keyboardType: const TextInputType.numberWithOptions(
                    decimal: true,
                  ),
                  decoration: const InputDecoration(
                    labelText: 'Fat (g)',
                    hintText: '0',
                    border: OutlineInputBorder(),
                  ),
                  onChanged: (_) => _isCustomFatAutoFilled = false,
                ),
                if (widget.onSaveCustomFood != null) ...<Widget>[
                  const SizedBox(height: 6),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Save to my foods'),
                    subtitle: const Text('Reuse this food in future searches'),
                    value: _saveToCatalog,
                    onChanged: (value) =>
                        setState(() => _saveToCatalog = value),
                  ),
                ],
              ],
              if (widget.loggedToday.isNotEmpty) ...<Widget>[
                const SizedBox(height: 12),
                Material(
                  color: colorScheme.surfaceContainerLow,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                    side: BorderSide(
                      color: colorScheme.outlineVariant.withValues(alpha: 0.7),
                    ),
                  ),
                  clipBehavior: Clip.antiAlias,
                  child: Theme(
                    data: theme.copyWith(dividerColor: Colors.transparent),
                    child: ExpansionTile(
                      dense: true,
                      tilePadding: const EdgeInsets.symmetric(horizontal: 12),
                      childrenPadding: const EdgeInsets.fromLTRB(12, 0, 12, 8),
                      title: Text(
                        'Logged today (${widget.loggedToday.length} · '
                        '${widget.loggedToday.fold<double>(0, (s, l) => s + l.kcal).round()} kcal)',
                        style: theme.textTheme.labelLarge?.copyWith(
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                      children: widget.loggedToday.map((log) {
                        return Padding(
                          padding: const EdgeInsets.symmetric(vertical: 3),
                          child: Row(
                            children: <Widget>[
                              Expanded(
                                child: Text(
                                  '${log.foodName} · ${log.mealType.label}',
                                  style: theme.textTheme.bodySmall,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                              const SizedBox(width: 8),
                              Text(
                                '${log.kcal.round()} kcal',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: colorScheme.onSurfaceVariant,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ],
                          ),
                        );
                      }).toList(),
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              Text(
                'Meal',
                style: theme.textTheme.labelMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: MealType.values.map((mealType) {
                  return ChoiceChip(
                    label: Text(mealType.label),
                    selected: _selectedMealType == mealType,
                    onSelected: (_) =>
                        setState(() => _selectedMealType = mealType),
                  );
                }).toList(),
              ),
              if (_validationError != null) ...<Widget>[
                const SizedBox(height: 10),
                Text(
                  _validationError!,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.error,
                  ),
                ),
              ],
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: _confirm,
                icon: Icon(
                  widget.initialLog != null
                      ? Icons.check_rounded
                      : Icons.add_rounded,
                ),
                label: Text(
                  widget.initialLog != null ? 'Save Changes' : 'Add Meal',
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EditCatalogItemDialog extends StatefulWidget {
  const _EditCatalogItemDialog({required this.food});
  final NutritionFood food;

  @override
  State<_EditCatalogItemDialog> createState() => _EditCatalogItemDialogState();
}

class _EditCatalogItemDialogState extends State<_EditCatalogItemDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _gramsController;
  late final TextEditingController _labelController;
  late final TextEditingController _kcalController;
  late final TextEditingController _proteinController;
  late final TextEditingController _carbsController;
  late final TextEditingController _fatController;
  String? _errorText;

  static String _fmt(double value) {
    final rounded = value.roundToDouble();
    if ((value - rounded).abs() < 0.05) return rounded.round().toString();
    return value.toStringAsFixed(1);
  }

  static double? _parsePositiveDouble(String raw) {
    final val = double.tryParse(raw.trim().replaceAll(',', '.'));
    if (val == null || !val.isFinite || val <= 0) return null;
    return val;
  }

  static double _parseNonNegativeOrZero(String raw) {
    final val = double.tryParse(raw.trim().replaceAll(',', '.'));
    if (val == null || !val.isFinite || val < 0) return 0.0;
    return val;
  }

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.food.name);
    _gramsController = TextEditingController(
      text: _fmt(widget.food.defaultServingGrams),
    );
    _labelController = TextEditingController(text: widget.food.servingLabel);
    _kcalController = TextEditingController(
      text: _fmt(widget.food.kcalPer100g),
    );
    _proteinController = TextEditingController(
      text: _fmt(widget.food.proteinPer100g),
    );
    _carbsController = TextEditingController(
      text: _fmt(widget.food.carbsPer100g),
    );
    _fatController = TextEditingController(text: _fmt(widget.food.fatPer100g));
  }

  @override
  void dispose() {
    _nameController.dispose();
    _gramsController.dispose();
    _labelController.dispose();
    _kcalController.dispose();
    _proteinController.dispose();
    _carbsController.dispose();
    _fatController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Catalog Item'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              controller: _nameController,
              textCapitalization: TextCapitalization.sentences,
              decoration: const InputDecoration(
                labelText: 'Food name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _gramsController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Default serving (g)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _labelController,
              decoration: const InputDecoration(
                labelText: 'Serving label',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _kcalController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Calories / 100g (kcal)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _proteinController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Protein / 100g (g)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _carbsController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Carbs / 100g (g)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _fatController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Fat / 100g (g)',
                border: OutlineInputBorder(),
              ),
            ),
            if (_errorText != null) ...<Widget>[
              const SizedBox(height: 8),
              Text(
                _errorText!,
                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: Theme.of(context).colorScheme.error,
                ),
              ),
            ],
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameController.text.trim();
            final grams = _parsePositiveDouble(_gramsController.text);
            final kcal = double.tryParse(
              _kcalController.text.trim().replaceAll(',', '.'),
            );
            if (name.isEmpty ||
                grams == null ||
                kcal == null ||
                !kcal.isFinite ||
                kcal < 0) {
              setState(() {
                _errorText =
                    'Enter valid name, serving (>0 g), and kcal (>=0).';
              });
              return;
            }
            final rawLabel = _labelController.text.trim();
            final servingLabel = rawLabel.isNotEmpty
                ? rawLabel
                : '${grams.round()} g';
            Navigator.of(context).pop(
              widget.food.copyWith(
                name: name,
                defaultServingGrams: grams,
                servingLabel: servingLabel,
                kcalPer100g: kcal,
                proteinPer100g: _parseNonNegativeOrZero(
                  _proteinController.text,
                ),
                carbsPer100g: _parseNonNegativeOrZero(_carbsController.text),
                fatPer100g: _parseNonNegativeOrZero(_fatController.text),
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
