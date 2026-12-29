import 'dart:typed_data';

import 'package:flutter/material.dart';

import '../ai/food_ocr_parser.dart';
import '../ai/nutrition_estimator.dart';
import '../ml/nutrition_catalog.dart';
import '../ml/nutrition_mapper.dart';
import '../models/food_recognition_result.dart';
import '../models/meal_log.dart';
import '../models/meal_type.dart';
import '../models/nutrition_food.dart';
import 'nutrition_autofill_helper.dart';

/// Modal confirmation sheet after offline AI food recognition.
///
/// Lets the user switch among top mapped predictions, search [catalog] for a
/// different food, adjust serving grams (with live macro scaling), optionally
/// switch to custom nutrition fields, and select [MealType] before saving.
class FoodConfirmationSheet extends StatefulWidget {
  const FoodConfirmationSheet({
    super.key,
    required this.mappedPredictions,
    required this.catalog,
    required this.initialMealType,
    this.previewBytes,
    this.targetDate,
    this.onConfirmPlate,
    this.estimator,
    this.isAiModelReady = false,
    this.onOpenAiModelManager,
    this.ocrResult,
    this.recognitionResult,
    this.onSaveCustomFood,
  });

  final List<MappedFoodPrediction> mappedPredictions;
  final NutritionCatalog catalog;
  final MealType initialMealType;
  final Uint8List? previewBytes;
  final DateTime? targetDate;
  final ValueChanged<List<MealLog>>? onConfirmPlate;
  final NutritionEstimator? estimator;
  final bool isAiModelReady;
  final VoidCallback? onOpenAiModelManager;
  final FoodOcrResult? ocrResult;
  final FoodRecognitionResult? recognitionResult;
  final ValueChanged<NutritionFood>? onSaveCustomFood;

  @override
  State<FoodConfirmationSheet> createState() => _FoodConfirmationSheetState();
}

class _FoodConfirmationSheetState extends State<FoodConfirmationSheet> {
  static const NutritionFood _fallbackFood = NutritionFood(
    id: 'mixed_meal',
    name: 'Mixed Meal',
    category: 'mixed',
    kcalPer100g: 165.0,
    proteinPer100g: 9.0,
    carbsPer100g: 18.0,
    fatPer100g: 6.0,
    defaultServingGrams: 250.0,
    servingLabel: '1 plate (250g)',
  );

  late NutritionFood _selectedFood;
  late MealType _selectedMealType;
  late final TextEditingController _gramsController;
  late final TextEditingController _searchController;
  late final TextEditingController _customNameController;
  late final TextEditingController _customKcalController;
  late final TextEditingController _customProteinController;
  late final TextEditingController _customCarbsController;
  late final TextEditingController _customFatController;

  bool _isCustomMode = false;
  bool _showCatalogSearch = false;
  bool _isEstimating = false;
  NutritionEstimate? _lastEstimate;
  String? _validationError;
  bool _ocrPerServing = true;
  bool _saveOcrToMyFoods = false;
  double? _ocrBaseGrams;
  final List<MealLog> _plateItems = <MealLog>[];
  final Set<String> _appliedAdjustmentIds = <String>{};
  late final NutritionEstimator _estimator;

  RecognizedFoodItem? get _primaryRecognizedItem {
    final items = widget.recognitionResult?.items;
    if (items == null || items.isEmpty) return null;
    return items.first;
  }

  List<SuggestedAdjustment> get _availableAdjustments {
    final item = _primaryRecognizedItem;
    if (item == null) return const <SuggestedAdjustment>[];
    return item.suggestedAdjustments;
  }

  NutritionMacrosProfile _appliedAdjustmentDeltaMacros() {
    var total = NutritionMacrosProfile.zero;
    for (final adj in _availableAdjustments) {
      if (_appliedAdjustmentIds.contains(adj.id)) {
        total = total + adj.deltaMacros;
      }
    }
    return total;
  }

  double _appliedAdjustmentDeltaGrams() {
    var total = 0.0;
    for (final adj in _availableAdjustments) {
      if (_appliedAdjustmentIds.contains(adj.id)) {
        total += adj.deltaGrams;
      }
    }
    return total;
  }

  List<String> _activeHiddenIngredientFlags() {
    final flags = <String>{...?_primaryRecognizedItem?.hiddenIngredientFlags};
    for (final adj in _availableAdjustments) {
      if (_appliedAdjustmentIds.contains(adj.id) && adj.flag != null) {
        flags.add(adj.flag!);
      }
    }
    return List<String>.unmodifiable(flags);
  }

  @override
  void initState() {
    super.initState();
    _selectedMealType = widget.initialMealType;
    _selectedFood = _initialFood();
    _estimator =
        widget.estimator ?? HybridNutritionEstimator(catalog: widget.catalog);

    _gramsController = TextEditingController(
      text: _formatNumber(_selectedFood.defaultServingGrams),
    );
    _searchController = TextEditingController();
    _customNameController = TextEditingController(text: _selectedFood.name);

    final initialMacros = _selectedFood.defaultServingMacros;
    _customKcalController = TextEditingController(
      text: _formatNumber(initialMacros.kcal),
    );
    _customProteinController = TextEditingController(
      text: _formatNumber(initialMacros.proteinGrams),
    );
    _customCarbsController = TextEditingController(
      text: _formatNumber(initialMacros.carbsGrams),
    );
    _customFatController = TextEditingController(
      text: _formatNumber(initialMacros.fatGrams),
    );

    if (widget.ocrResult != null) {
      _isCustomMode = true;
      _applyOcrResult(widget.ocrResult!);
    }
    for (final adj in _availableAdjustments) {
      if (adj.defaultApplied) {
        _appliedAdjustmentIds.add(adj.id);
      }
    }
  }

  void _applyOcrResult(FoodOcrResult raw) {
    final effective = (_ocrPerServing && raw.servingsCount > 1)
        ? raw.scaledForServings(raw.servingsCount)
        : raw;
    _ocrBaseGrams = effective.servingGrams > 0 ? effective.servingGrams : 100.0;
    _customNameController.text = effective.title;
    _gramsController.text = _formatNumber(effective.servingGrams);
    _customKcalController.text = _formatNumber(effective.kcal);
    _customProteinController.text = _formatNumber(effective.proteinGrams);
    _customCarbsController.text = _formatNumber(effective.carbsGrams);
    _customFatController.text = _formatNumber(effective.fatGrams);
  }

  void _scaleCurrentMacrosToGrams(double targetGrams) {
    final baseGrams = _ocrBaseGrams;
    if (baseGrams == null || baseGrams <= 0 || targetGrams <= 0) return;
    final factor = targetGrams / baseGrams;
    final currentKcal = _parseNonNegativeOrZero(_customKcalController.text);
    final currentProtein = _parseNonNegativeOrZero(
      _customProteinController.text,
    );
    final currentCarbs = _parseNonNegativeOrZero(_customCarbsController.text);
    final currentFat = _parseNonNegativeOrZero(_customFatController.text);
    setState(() {
      _customKcalController.text = _formatNumber(currentKcal * factor);
      _customProteinController.text = _formatNumber(currentProtein * factor);
      _customCarbsController.text = _formatNumber(currentCarbs * factor);
      _customFatController.text = _formatNumber(currentFat * factor);
      _ocrBaseGrams = targetGrams;
      _validationError = null;
    });
  }

  NutritionFood _initialFood() {
    if (widget.mappedPredictions.isNotEmpty) {
      return widget.mappedPredictions.first.match.food;
    }
    return widget.catalog.findById('mixed_meal') ??
        (widget.catalog.foods.isNotEmpty
            ? widget.catalog.foods.first
            : _fallbackFood);
  }

  @override
  void dispose() {
    _gramsController.dispose();
    _searchController.dispose();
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

  void _selectCatalogFood(NutritionFood food) {
    final scaledGrams = food.defaultServingGrams;
    final macros = food.macrosForGrams(scaledGrams);
    setState(() {
      _selectedFood = food;
      _isCustomMode = false;
      _showCatalogSearch = false;
      _validationError = null;
      _gramsController.text = _formatNumber(scaledGrams);
      _customNameController.text = food.name;
      _customKcalController.text = _formatNumber(macros.kcal);
      _customProteinController.text = _formatNumber(macros.proteinGrams);
      _customCarbsController.text = _formatNumber(macros.carbsGrams);
      _customFatController.text = _formatNumber(macros.fatGrams);
    });
  }

  void _toggleCustomMode(bool custom) {
    if (custom == _isCustomMode) return;
    if (custom) {
      final grams =
          _parsePositiveDouble(_gramsController.text) ??
          _selectedFood.defaultServingGrams;
      final macros = _selectedFood.macrosForGrams(grams);
      _customNameController.text = _selectedFood.name;
      _customKcalController.text = _formatNumber(macros.kcal);
      _customProteinController.text = _formatNumber(macros.proteinGrams);
      _customCarbsController.text = _formatNumber(macros.carbsGrams);
      _customFatController.text = _formatNumber(macros.fatGrams);
    }
    setState(() {
      _isCustomMode = custom;
      _validationError = null;
    });
  }

  void _clearCustomMacros() {
    setState(() {
      _customKcalController.clear();
      _customProteinController.clear();
      _customCarbsController.clear();
      _customFatController.clear();
      _ocrBaseGrams =
          _parsePositiveDouble(_gramsController.text) ?? _ocrBaseGrams;
      _lastEstimate = null;
      _validationError = null;
    });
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
    try {
      final estimate = await NutritionAutoFillHelper.fillEmptyFields(
        estimator: _estimator,
        nameController: _customNameController,
        gramsController: _gramsController,
        kcalController: _customKcalController,
        proteinController: _customProteinController,
        carbsController: _customCarbsController,
        fatController: _customFatController,
      );
      if (!mounted) return;
      setState(() {
        _lastEstimate = estimate;
        if (estimate != null) {
          _ocrBaseGrams =
              _parsePositiveDouble(_gramsController.text) ??
              estimate.servingGrams;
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

  MealLog? _buildCurrentLog() {
    final grams = _parsePositiveDouble(_gramsController.text);
    if (grams == null) {
      setState(() {
        _validationError = 'Enter a serving size greater than 0 g.';
      });
      return null;
    }

    final loggedAt = _resolveLoggedAt();
    final adjMacros = _appliedAdjustmentDeltaMacros();
    final adjGrams = _appliedAdjustmentDeltaGrams();
    final primaryItem = _primaryRecognizedItem;
    final activeFlags = _activeHiddenIngredientFlags();
    final effectiveGrams = grams + adjGrams;
    final effectiveFiber =
        (widget.ocrResult?.fiberGrams ?? primaryItem?.macros.fiberG ?? 0.0) +
        adjMacros.fiberG;
    final effectiveSugar =
        (widget.ocrResult?.sugarGrams ?? primaryItem?.macros.sugarG ?? 0.0) +
        adjMacros.sugarG;
    final effectiveSodium =
        (widget.ocrResult?.sodiumMg ?? primaryItem?.macros.sodiumMg ?? 0.0) +
        adjMacros.sodiumMg;

    if (_isCustomMode) {
      final name = _customNameController.text.trim();
      if (name.isEmpty) {
        setState(() {
          _validationError = 'Enter a food name.';
        });
        return null;
      }
      final kcal = double.tryParse(
        _customKcalController.text.trim().replaceAll(',', '.'),
      );
      if (kcal == null || !kcal.isFinite || kcal < 0) {
        setState(() {
          _validationError = 'Enter valid calories (0 or greater).';
        });
        return null;
      }
      return MealLog.create(
        foodName: name,
        mealType: _selectedMealType,
        servingGrams: effectiveGrams,
        kcal: kcal + adjMacros.calories,
        proteinGrams:
            _parseNonNegativeOrZero(_customProteinController.text) +
            adjMacros.proteinG,
        carbsGrams:
            _parseNonNegativeOrZero(_customCarbsController.text) +
            adjMacros.carbsG,
        fatGrams:
            _parseNonNegativeOrZero(_customFatController.text) + adjMacros.fatG,
        fiberGrams: effectiveFiber > 0 ? effectiveFiber : null,
        sugarGrams: effectiveSugar > 0 ? effectiveSugar : null,
        sodiumMg: effectiveSodium > 0 ? effectiveSodium : null,
        canonicalDbId: primaryItem?.canonicalDbId,
        confidenceScore: primaryItem?.confidenceScore,
        hiddenIngredientFlags: activeFlags,
        loggedAt: loggedAt,
      );
    }

    final baseLog = MealLog.fromNutritionFood(
      food: _selectedFood,
      mealType: _selectedMealType,
      servingGrams: grams,
      loggedAt: loggedAt,
    );
    return baseLog.copyWith(
      servingGrams: effectiveGrams,
      kcal: baseLog.kcal + adjMacros.calories,
      proteinGrams: baseLog.proteinGrams + adjMacros.proteinG,
      carbsGrams: baseLog.carbsGrams + adjMacros.carbsG,
      fatGrams: baseLog.fatGrams + adjMacros.fatG,
      fiberGrams: effectiveFiber > 0 ? effectiveFiber : baseLog.fiberGrams,
      sugarGrams: effectiveSugar > 0 ? effectiveSugar : baseLog.sugarGrams,
      sodiumMg: effectiveSodium > 0 ? effectiveSodium : baseLog.sodiumMg,
      canonicalDbId: primaryItem?.canonicalDbId ?? baseLog.canonicalDbId,
      confidenceScore: primaryItem?.confidenceScore,
      hiddenIngredientFlags: activeFlags,
    );
  }

  void _addCurrentItemToPlate() {
    final current = _buildCurrentLog();
    if (current == null) return;
    setState(() {
      _plateItems.add(current);
      _showCatalogSearch = true;
      _searchController.clear();
      _validationError = null;
      if (_isCustomMode) {
        _isCustomMode = false;
      }
    });
  }

  void _maybeSaveOcrCustomFood(MealLog current) {
    if (widget.ocrResult == null || !_saveOcrToMyFoods) return;
    final onSave = widget.onSaveCustomFood;
    if (onSave == null || current.servingGrams <= 0) return;
    final scale = 100.0 / current.servingGrams;
    final slug = current.foodName
        .toLowerCase()
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
    final id =
        'custom_${slug.isEmpty ? 'ocr' : slug}_${DateTime.now().millisecondsSinceEpoch}';
    onSave(
      NutritionFood(
        id: id,
        name: current.foodName,
        category: 'custom',
        kcalPer100g: current.kcal * scale,
        proteinPer100g: current.proteinGrams * scale,
        carbsPer100g: current.carbsGrams * scale,
        fatPer100g: current.fatGrams * scale,
        defaultServingGrams: current.servingGrams,
        servingLabel: '1 serving (${current.servingGrams.round()}g)',
      ),
    );
  }

  void _confirm() {
    final current = _buildCurrentLog();
    if (current == null) return;
    _maybeSaveOcrCustomFood(current);

    final onConfirmPlate = widget.onConfirmPlate;
    if (onConfirmPlate != null) {
      final allItems = <MealLog>[
        ..._plateItems.map(
          (item) => item.copyWith(mealType: _selectedMealType),
        ),
        current,
      ];
      onConfirmPlate(allItems);
      Navigator.of(context).pop();
      return;
    }

    Navigator.of(context).pop(current);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final bottomInset = MediaQuery.viewInsetsOf(context).bottom;
    final bottomPadding = MediaQuery.paddingOf(context).bottom;

    final grams = _parsePositiveDouble(_gramsController.text) ?? 0.0;
    final scaledMacros = _selectedFood.macrosForGrams(grams);
    final topMapped = widget.mappedPredictions.take(5).toList();
    final searchResults = _showCatalogSearch
        ? widget.catalog.search(_searchController.text, limit: 15)
        : const <NutritionFood>[];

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
                children: <Widget>[
                  if (widget.previewBytes != null) ...<Widget>[
                    ClipRRect(
                      borderRadius: BorderRadius.circular(12),
                      child: Image.memory(
                        widget.previewBytes!,
                        width: 64,
                        height: 64,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const SizedBox(
                          width: 64,
                          height: 64,
                          child: Icon(Icons.image_not_supported_outlined),
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                  ],
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Text(
                          widget.ocrResult == null
                              ? 'Confirm Snap'
                              : widget.ocrResult!.type ==
                                    FoodOcrResultType.nutritionLabel
                              ? 'Nutrition Label OCR'
                              : 'Recipe OCR',
                          style: theme.textTheme.titleLarge?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          widget.ocrResult != null
                              ? (widget.ocrResult!.type ==
                                        FoodOcrResultType.nutritionLabel
                                    ? 'OCR · Nutrition label'
                                    : 'Recipe · ${widget.ocrResult!.servingsCount} servings')
                              : topMapped.isNotEmpty
                              ? 'On-device LiteRT · '
                                    '${topMapped.first.prediction.confidencePercent.round()}%'
                              : 'No confident match found — review or search below.',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: colorScheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close),
                    tooltip: 'Cancel',
                    onPressed: () => Navigator.of(context).pop(),
                  ),
                ],
              ),
              if (topMapped.isNotEmpty) ...<Widget>[
                const SizedBox(height: 14),
                Text(
                  'Top matches',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: topMapped.map((entry) {
                    final food = entry.match.food;
                    final isSelected =
                        !_isCustomMode && _selectedFood.id == food.id;
                    return ChoiceChip(
                      label: Text(
                        '${food.name} · ${entry.prediction.confidencePercent.round()}%',
                      ),
                      selected: isSelected,
                      onSelected: (_) => _selectCatalogFood(food),
                    );
                  }).toList(),
                ),
              ],
              if (widget.ocrResult != null) ...<Widget>[
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: <Widget>[
                    Chip(
                      avatar: const Icon(
                        Icons.document_scanner_rounded,
                        size: 16,
                      ),
                      label: Text(
                        widget.ocrResult!.type ==
                                FoodOcrResultType.nutritionLabel
                            ? 'Nutrition label detected'
                            : 'Recipe detected (${widget.ocrResult!.matchedIngredients.length} ingredients)',
                      ),
                    ),
                    if (widget.ocrResult!.type == FoodOcrResultType.recipe &&
                        widget.ocrResult!.servingsCount > 1) ...<Widget>[
                      ChoiceChip(
                        label: Text(
                          'Per serving (1/${widget.ocrResult!.servingsCount})',
                        ),
                        selected: _ocrPerServing,
                        onSelected: (_) {
                          setState(() {
                            _ocrPerServing = true;
                            _applyOcrResult(widget.ocrResult!);
                          });
                        },
                      ),
                      ChoiceChip(
                        label: const Text('Whole recipe'),
                        selected: !_ocrPerServing,
                        onSelected: (_) {
                          setState(() {
                            _ocrPerServing = false;
                            _applyOcrResult(widget.ocrResult!);
                          });
                        },
                      ),
                    ],
                  ],
                ),
                if (widget.ocrResult!.type ==
                    FoodOcrResultType.nutritionLabel) ...<Widget>[
                  const SizedBox(height: 8),
                  Builder(
                    builder: (context) {
                      final raw = widget.ocrResult!;
                      final baseGrams =
                          _parsePositiveDouble(_gramsController.text) ??
                          (raw.servingGrams > 0 ? raw.servingGrams : 100.0);
                      final parsedKcal = double.tryParse(
                        _customKcalController.text.trim().replaceAll(',', '.'),
                      );
                      final currentKcal =
                          (parsedKcal != null &&
                              parsedKcal.isFinite &&
                              parsedKcal >= 0)
                          ? parsedKcal
                          : raw.kcal;
                      final kcal100 = (currentKcal * (100.0 / baseGrams))
                          .round();
                      final kj100 = (kcal100 * 4.184).round();
                      return Text(
                        'Per 100 g: $kcal100 kcal ($kj100 kJ)',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      );
                    },
                  ),
                ],
                if (widget.ocrResult!.type == FoodOcrResultType.recipe &&
                    widget
                        .ocrResult!
                        .matchedIngredients
                        .isNotEmpty) ...<Widget>[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: colorScheme.surfaceContainerLow,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: colorScheme.outlineVariant.withValues(
                          alpha: 0.7,
                        ),
                      ),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: <Widget>[
                            Text(
                              'Detected ingredients (${widget.ocrResult!.matchedIngredients.length})',
                              style: theme.textTheme.labelMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (_ocrPerServing &&
                                widget.ocrResult!.servingsCount > 1)
                              Text(
                                '÷ ${widget.ocrResult!.servingsCount} servings',
                                style: theme.textTheme.labelSmall?.copyWith(
                                  color: colorScheme.primary,
                                ),
                              ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        ...widget.ocrResult!.matchedIngredients.map(
                          (ingredient) => Padding(
                            padding: const EdgeInsets.symmetric(vertical: 2),
                            child: Text(
                              '• $ingredient',
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: colorScheme.onSurfaceVariant,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ],
              if (widget.recognitionResult != null &&
                  (widget.recognitionResult!.needsUserConfirmation ||
                      _availableAdjustments.isNotEmpty)) ...<Widget>[
                const SizedBox(height: 12),
                if (widget.recognitionResult!.needsUserConfirmation)
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: BoxDecoration(
                      color: colorScheme.errorContainer.withValues(alpha: 0.45),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      children: <Widget>[
                        Icon(
                          Icons.warning_amber_rounded,
                          size: 18,
                          color: colorScheme.onErrorContainer,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'Please verify portion & macros '
                            '(${widget.recognitionResult!.confirmationReasons.join(', ').replaceAll('_', ' ')})',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: colorScheme.onErrorContainer,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                if (_availableAdjustments.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 8),
                  Text(
                    'Quick adjustments (hidden ingredients & portion)',
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 8,
                    runSpacing: 6,
                    children: _availableAdjustments.map((adj) {
                      final selected = _appliedAdjustmentIds.contains(adj.id);
                      return FilterChip(
                        label: Text(
                          '${adj.label} (+${adj.deltaMacros.calories.round()} kcal)',
                        ),
                        selected: selected,
                        onSelected: (value) {
                          setState(() {
                            if (value) {
                              _appliedAdjustmentIds.add(adj.id);
                            } else {
                              _appliedAdjustmentIds.remove(adj.id);
                            }
                          });
                        },
                      );
                    }).toList(),
                  ),
                ],
              ],
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: OutlinedButton.icon(
                      icon: Icon(
                        _showCatalogSearch
                            ? Icons.expand_less
                            : Icons.search_rounded,
                      ),
                      label: Text(
                        _showCatalogSearch ? 'Hide catalog' : 'Switch food',
                      ),
                      onPressed: () {
                        setState(() {
                          _showCatalogSearch = !_showCatalogSearch;
                        });
                      },
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilterChip(
                    label: const Text('Custom'),
                    selected: _isCustomMode,
                    onSelected: _toggleCustomMode,
                  ),
                ],
              ),
              if (_showCatalogSearch) ...<Widget>[
                const SizedBox(height: 10),
                TextField(
                  controller: _searchController,
                  decoration: InputDecoration(
                    hintText: 'Search nutrition catalog...',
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
                const SizedBox(height: 8),
                ConstrainedBox(
                  constraints: const BoxConstraints(maxHeight: 190),
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      border: Border.all(color: colorScheme.outlineVariant),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: searchResults.isEmpty
                        ? const Center(
                            child: Padding(
                              padding: EdgeInsets.all(16),
                              child: Text('No matching foods found.'),
                            ),
                          )
                        : ListView.separated(
                            shrinkWrap: true,
                            itemCount: searchResults.length,
                            separatorBuilder: (_, _) =>
                                const Divider(height: 1),
                            itemBuilder: (context, index) {
                              final food = searchResults[index];
                              return ListTile(
                                dense: true,
                                title: Text(food.name),
                                subtitle: Text(
                                  '${food.servingLabel} · '
                                  '${food.defaultServingMacros.kcal.round()} kcal',
                                ),
                                trailing: _selectedFood.id == food.id
                                    ? Icon(
                                        Icons.check_circle,
                                        color: colorScheme.primary,
                                      )
                                    : null,
                                onTap: () => _selectCatalogFood(food),
                              );
                            },
                          ),
                  ),
                ),
              ],
              const SizedBox(height: 14),
              if (!_isCustomMode) ...<Widget>[
                Container(
                  padding: const EdgeInsets.all(14),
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
                              _selectedFood.name,
                              style: theme.textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                          Text(
                            '${scaledMacros.kcal.round()} kcal',
                            style: theme.textTheme.titleMedium?.copyWith(
                              color: colorScheme.primary,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Default serving: ${_selectedFood.servingLabel}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ),
                      ),
                      const SizedBox(height: 8),
                      Text(
                        'Protein ${scaledMacros.proteinGrams.toStringAsFixed(1)} g · '
                        'Carbs ${scaledMacros.carbsGrams.toStringAsFixed(1)} g · '
                        'Fat ${scaledMacros.fatGrams.toStringAsFixed(1)} g',
                        style: theme.textTheme.bodyMedium,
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
                  onChanged: (_) => setState(() {
                    _validationError = null;
                  }),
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
                          final g = _selectedFood.defaultServingGrams * mult;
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
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _gramsController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Serving (g)',
                          hintText: 'Auto',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) =>
                            setState(() => _validationError = null),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: TextField(
                        controller: _customKcalController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Calories (kcal)',
                          hintText: '0',
                          border: OutlineInputBorder(),
                        ),
                        onChanged: (_) =>
                            setState(() => _validationError = null),
                      ),
                    ),
                  ],
                ),
                if (widget.ocrResult?.type ==
                    FoodOcrResultType.nutritionLabel) ...<Widget>[
                  Builder(
                    builder: (context) {
                      final currentGrams = _parsePositiveDouble(
                        _gramsController.text,
                      );
                      final baseGrams = _ocrBaseGrams;
                      if (currentGrams == null ||
                          baseGrams == null ||
                          (currentGrams - baseGrams).abs() < 0.05) {
                        return const SizedBox.shrink();
                      }
                      return Padding(
                        padding: const EdgeInsets.only(top: 8),
                        child: Align(
                          alignment: Alignment.centerLeft,
                          child: ActionChip(
                            avatar: const Icon(
                              Icons.calculate_outlined,
                              size: 16,
                            ),
                            label: Text(
                              'Scale macros to ${_formatNumber(currentGrams)} g',
                            ),
                            onPressed: () =>
                                _scaleCurrentMacrosToGrams(currentGrams),
                          ),
                        ),
                      );
                    },
                  ),
                ],
                const SizedBox(height: 8),
                Row(
                  children: <Widget>[
                    OutlinedButton.icon(
                      onPressed: _isEstimating ? null : _runAutoFill,
                      icon: _isEstimating
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.auto_awesome_rounded, size: 18),
                      label: Text(
                        _isEstimating ? 'Estimating...' : 'Auto-fill',
                      ),
                    ),
                    const SizedBox(width: 8),
                    TextButton(
                      onPressed: _clearCustomMacros,
                      child: const Text('Clear'),
                    ),
                    if (_lastEstimate != null) ...<Widget>[
                      const SizedBox(width: 6),
                      Flexible(
                        child: NutritionAutoFillSourceChip(
                          estimate: _lastEstimate!,
                          isAiModelReady: widget.isAiModelReady,
                          onOpenAiModelManager: widget.onOpenAiModelManager,
                        ),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                Row(
                  children: <Widget>[
                    Expanded(
                      child: TextField(
                        controller: _customProteinController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Protein (g)',
                          hintText: '0',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _customCarbsController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Carbs (g)',
                          hintText: '0',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        controller: _customFatController,
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        decoration: const InputDecoration(
                          labelText: 'Fat (g)',
                          hintText: '0',
                          border: OutlineInputBorder(),
                        ),
                      ),
                    ),
                  ],
                ),
                if (widget.ocrResult != null) ...<Widget>[
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Save to my foods'),
                    subtitle: Text(
                      widget.ocrResult!.type == FoodOcrResultType.recipe
                          ? 'Reuse this serving in future searches'
                          : 'Reuse this food in future searches',
                    ),
                    value: _saveOcrToMyFoods,
                    onChanged: (value) {
                      setState(() {
                        _saveOcrToMyFoods = value;
                      });
                    },
                  ),
                ],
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
              if (_plateItems.isNotEmpty) ...<Widget>[
                const SizedBox(height: 14),
                Text(
                  'Plate items (${_plateItems.length})',
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 6),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: List<Widget>.generate(_plateItems.length, (index) {
                    final item = _plateItems[index];
                    return InputChip(
                      label: Text(
                        '${item.foodName} (${item.kcal.round()} kcal)',
                      ),
                      onDeleted: () {
                        setState(() {
                          _plateItems.removeAt(index);
                        });
                      },
                    );
                  }),
                ),
              ],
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
              if (widget.onConfirmPlate != null)
                Row(
                  children: <Widget>[
                    Expanded(
                      child: OutlinedButton.icon(
                        onPressed: _addCurrentItemToPlate,
                        icon: const Icon(Icons.playlist_add_rounded),
                        label: const Text('Add to plate'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton.icon(
                        onPressed: _confirm,
                        icon: const Icon(Icons.check_rounded),
                        label: Text(
                          _plateItems.isEmpty
                              ? 'Log Meal'
                              : 'Log ${_plateItems.length + 1} Items',
                        ),
                      ),
                    ),
                  ],
                )
              else
                FilledButton.icon(
                  onPressed: _confirm,
                  icon: const Icon(Icons.check_rounded),
                  label: const Text('Log Meal'),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
