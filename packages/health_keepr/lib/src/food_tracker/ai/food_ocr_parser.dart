import 'package:flutter/foundation.dart';

import '../ml/nutrition_mapper.dart';
import 'nutrition_estimator.dart';

/// Category of structured food data extracted from an image via OCR.
enum FoodOcrResultType { nutritionLabel, recipe }

/// Structured nutrition data parsed from a nutrition label or recipe screenshot.
@immutable
class FoodOcrResult {
  const FoodOcrResult({
    required this.type,
    required this.title,
    required this.servingGrams,
    required this.kcal,
    required this.proteinGrams,
    required this.carbsGrams,
    required this.fatGrams,
    required this.rawText,
    this.matchedIngredients = const <String>[],
    this.servingsCount = 1,
  });

  final FoodOcrResultType type;
  final String title;
  final double servingGrams;
  final double kcal;
  final double proteinGrams;
  final double carbsGrams;
  final double fatGrams;
  final String rawText;
  final List<String> matchedIngredients;
  final int servingsCount;

  /// Returns a copy scaled down by [divisor] (used for per-serving recipe values).
  FoodOcrResult scaledForServings(int divisor) {
    if (divisor <= 1) return this;
    return FoodOcrResult(
      type: type,
      title: title,
      servingGrams: servingGrams / divisor,
      kcal: kcal / divisor,
      proteinGrams: proteinGrams / divisor,
      carbsGrams: carbsGrams / divisor,
      fatGrams: fatGrams / divisor,
      rawText: rawText,
      matchedIngredients: matchedIngredients,
      servingsCount: servingsCount,
    );
  }
}

/// Pure-Dart parser that detects nutrition labels and recipe ingredient lists
/// from OCR text before falling back to photo food classification.
class FoodOcrParser {
  FoodOcrParser._();

  static final RegExp _labelHeaderPattern = RegExp(
    r'\b(nutrition(?:\s*(?:facts|information))?|voedingswaarden?|per\s*100\s*(?:g|ml)|per\s*(?:serving|portie|persoon)|p\.p\.)\b',
    caseSensitive: false,
  );
  static final RegExp _kcalPattern = RegExp(
    r'(\d+(?:[.,]\d+)?)\s*(?:kcal|cals?)\b',
    caseSensitive: false,
  );
  static final RegExp _caloriesLinePattern = RegExp(
    r'\b(?:calories|calorie[eë]n)\b[^0-9]*(\d+(?:[.,]\d+)?)|(?:^|\s)kcal\s*[:=]?\s+(\d+(?:[.,]\d+)?)\b',
    caseSensitive: false,
  );
  static final RegExp _energyKcalFallbackPattern = RegExp(
    r'\b(?:energie|energy)\b[^0-9]*(\d+(?:[.,]\d+)?)\b(?![\d.,]*\s*kj\b)',
    caseSensitive: false,
  );
  static final RegExp _kjPattern = RegExp(
    r'(\d+(?:[.,]\d+)?)\s*kj\b',
    caseSensitive: false,
  );
  static final RegExp _proteinPattern = RegExp(
    r'\b(?:protein|eiwitten|eiwit|eiw\.?)(?!\w)[^0-9]*(\d+(?:[.,]\d+)?)\s*g?\b',
    caseSensitive: false,
  );
  static final RegExp _numberBeforeProteinPattern = RegExp(
    r'(\d+(?:[.,]\d+)?)\s*g?\s*\b(?:protein|eiwitten|eiwit|eiw\.?)(?!\w)',
    caseSensitive: false,
  );
  static final RegExp _carbsPattern = RegExp(
    r'\b(?:total\s+carbohydrates?|carbohydrates?|carbs|koolhydraten|koolh\.?|kh)(?!\w)[^0-9]*(\d+(?:[.,]\d+)?)\s*g?\b',
    caseSensitive: false,
  );
  static final RegExp _numberBeforeCarbsPattern = RegExp(
    r'(\d+(?:[.,]\d+)?)\s*g?\s*\b(?:total\s+carbohydrates?|carbohydrates?|carbs|koolhydraten|koolh\.?|kh)(?!\w)',
    caseSensitive: false,
  );
  static final RegExp _fatPattern = RegExp(
    r'\b(?:total\s+fat|fat|vetten|vet)\b[^0-9]*(\d+(?:[.,]\d+)?)\s*g?\b',
    caseSensitive: false,
  );
  static final RegExp _numberBeforeFatPattern = RegExp(
    r'(\d+(?:[.,]\d+)?)\s*g?\s*\b(?:total\s+fat|fat|vetten|vet)\b',
    caseSensitive: false,
  );
  static final RegExp _saturatedFatPattern = RegExp(
    r'\b(?:saturated|saturates|verzadigde?|onverzadigde?|waarvan\s+verzadigd)\b',
    caseSensitive: false,
  );
  static final RegExp _columnarValuePattern = RegExp(
    r'^\s*~?\s*(\d+(?:[.,]\d+)?)\s*(kcal|kj|g|mg)?\s*$',
    caseSensitive: false,
  );
  static final RegExp _columnarLabelPattern = RegExp(
    r'^(?:energie|energy|calories|calorie[eë]n|kcal|koolhydraten|koolh\.?|carbs|carbohydrates?|total\s+carbohydrates?|eiwit(?:ten)?|eiw\.?|protein|vet(?:ten)?|total\s+fat|fat|waarvan\s+verzadigd|verzadigd(?:\s+vet)?|saturates|saturated\s+fat|waarvan\s+suikers|suikers|sugars|vezels|fibre|fiber|zout|salt|natrium|sodium)$',
    caseSensitive: false,
  );
  static final RegExp _servingPattern = RegExp(
    r'\b(?:serving(?:\s*size)?|portie|per)\b[^0-9]*(\d+(?:[.,]\d+)?)\s*(?:g|gr|gram|grams|ml)\b',
    caseSensitive: false,
  );
  static final RegExp _servingUnitInLabelPattern = RegExp(
    r'\b(?:serving(?:\s*size)?|portie|weight|gewicht)\s*\(\s*(?:g|gr|gram|grams|ml)\s*\)[^0-9]*(\d+(?:[.,]\d+)?)',
    caseSensitive: false,
  );
  static final RegExp _parentheticalGramsPattern = RegExp(
    r'\(\s*~?\s*(\d+(?:[.,]\d+)?)\s*(?:g|gr|gram|grams|ml)\s*\)',
    caseSensitive: false,
  );
  static final RegExp _explicitFoodNamePattern = RegExp(
    r'^(?:[-•*·○◦o]\s+)?(?:food\s*name|product\s*name|meal\s*name|item\s*name|name|naam|product|gerecht)\s*:\s*(.*)$',
    caseSensitive: false,
  );

  static final RegExp _servingsCountPattern = RegExp(
    r'(?:\b(?:serves|voor)\s*(\d+)|\b(?:aantal\s+personen|personen|porties?|servings?|yield)\s*[:\-]\s*(\d+)|makes\s+(\d+)\s*(?:servings?|portions?|porties?)|divide\s+into\s+(\d+)\s*(?:containers?|servings?|portions?)|(\d+)\s*(?:servings?|personen|porties?|pers\.?)\b)',
    caseSensitive: false,
  );
  static final RegExp _ingredientsHeaderPattern = RegExp(
    r'^\s*(?:ingredients|ingredi[eë]nten)\b',
    caseSensitive: false,
    multiLine: true,
  );
  static final RegExp _directionsHeaderPattern = RegExp(
    r'^\s*(?:directions|instructions|method|steps|bereiding|bereidingswijze)\s*:?\s*$',
    caseSensitive: false,
    multiLine: true,
  );
  static final RegExp _nutritionSectionHeaderPattern = RegExp(
    r'^\s*(?:voedingswaarden?|nutrition(?:\s*(?:facts|information))?)\b',
    caseSensitive: false,
  );
  static final RegExp _quantityPattern = RegExp(
    r'(\d+(?:[.,]\d+)?)\s*(?:kilo|kg|g|gr|gram|grams|ml|dl|cl|l|lb|lbs|oz|tbsp|tsp|cups?|eetlepels?|eetl\.?|el|theelepels?|theel\.?|tl|x)\b',
    caseSensitive: false,
  );
  static final RegExp _unitConversionPattern = RegExp(
    r'^\s*(\d+(?:[.,]\d+)?)\s*(tbsp|tsp|cups?|eetlepels?|eetl\.?|el|theelepels?|theel\.?|tl|lbs?|oz|dl|cl)\b\s*(?:of|van)?\s*(.+)$',
    caseSensitive: false,
  );
  static final RegExp _recipeChromeSkipPattern = RegExp(
    r'(\d|\b(?:ingredients|ingredi[eë]nten|serves|voor\s+\d|directions|instructions|bereiding|bereidingswijze|subscribe|follow\s+for\s+more|in\s+bio|bereidingstijd|kooktijd|totale\s+tijd|prep\s+time|cook\s+time|total\s+time|print\s+recipe|jump\s+to\s+recipe|voedingswaarden?|per\s+persoon|per\s+portie|per\s+serving|aantal\s+personen)\b|^#|^\s*(?:hoofdgerecht|lunch|ontbijt|diner|nagerecht|tussendoortje|bijgerecht|voorgerecht|vegetarisch|vegan|glutenvrij|lactosevrij|makkelijk|gemiddeld|moeilijk)\s*$)',
    caseSensitive: false,
  );
  static final RegExp _inlineMacroStripPattern = RegExp(
    r'\s+\d+(?:[.,]\d+)?\s*(?:kcal|cals?|g?\s*(?:protein|fat|carbs|carbohydrates?|eiwit(?:ten)?|vet(?:ten)?|koolhydraten))\b.*$',
    caseSensitive: false,
  );
  static final RegExp _socialChromePattern = RegExp(
    r'(?:^#|\bsubscribe\b|\bfollow\s+for\s+more\b|\bin\s+bio\b|@)',
    caseSensitive: false,
  );

  static Future<FoodOcrResult?> parse(
    String rawText, {
    required NutritionEstimator estimator,
  }) async {
    final trimmed = rawText.trim();
    if (trimmed.isEmpty) return null;

    final lines = trimmed
        .split(RegExp(r'\r?\n'))
        .map((l) => l.trim())
        .where((l) => l.isNotEmpty)
        .toList();
    if (lines.isEmpty) return null;

    final hasRecipeStructure = _ingredientsHeaderPattern.hasMatch(trimmed) ||
        _directionsHeaderPattern.hasMatch(trimmed);

    if (!hasRecipeStructure) {
      final labelResult = _tryParseNutritionLabel(trimmed, lines);
      if (labelResult != null) {
        return labelResult;
      }
    }

    final recipeResult = await _tryParseRecipe(trimmed, lines, estimator);
    if (recipeResult != null) {
      return recipeResult;
    }

    if (hasRecipeStructure) {
      return _tryParseNutritionLabel(trimmed, lines);
    }
    return null;
  }

  static FoodOcrResult? _tryParseNutritionLabel(
    String rawText,
    List<String> lines,
  ) {
    final hasHeader = _labelHeaderPattern.hasMatch(rawText);
    double? kcal;
    double? kj;
    double? protein;
    double? carbs;
    double? fat;
    double? servingGrams;

    // Pass 1: single-line matches (number-before-label or label-before-number on the same line).
    for (var i = 0; i < lines.length; i++) {
      final line = lines[i];

      kcal ??= _extractNumber(_kcalPattern, line) ??
          _extractNumber(_caloriesLinePattern, line) ??
          _extractNumber(_energyKcalFallbackPattern, line);
      kj ??= _extractNumber(_kjPattern, line);
      protein ??= _extractNumber(_numberBeforeProteinPattern, line) ??
          _extractNumber(_proteinPattern, line);
      carbs ??= _extractNumber(_numberBeforeCarbsPattern, line) ??
          _extractNumber(_carbsPattern, line);
      if (fat == null && !_saturatedFatPattern.hasMatch(line)) {
        fat = _extractNumber(_numberBeforeFatPattern, line) ??
            _extractNumber(_fatPattern, line);
      }
      servingGrams ??= _extractNumber(_servingUnitInLabelPattern, line) ??
          _extractNumber(_servingPattern, line);
    }

    // Pass 2: two-line combined matches (e.g. label on one line, value on next line).
    if (kcal == null ||
        protein == null ||
        carbs == null ||
        fat == null ||
        servingGrams == null) {
      for (var i = 0; i + 1 < lines.length; i++) {
        final line = lines[i];
        final next = lines[i + 1];
        final combined = '$line $next';

        kcal ??= _extractNumber(_caloriesLinePattern, combined) ??
            _extractNumber(_energyKcalFallbackPattern, combined);
        protein ??= _extractNumber(_proteinPattern, combined);
        carbs ??= _extractNumber(_carbsPattern, combined);
        if (fat == null &&
            !_saturatedFatPattern.hasMatch(line) &&
            !_saturatedFatPattern.hasMatch(next)) {
          fat = _extractNumber(_fatPattern, combined);
        }
        servingGrams ??= _extractNumber(_servingUnitInLabelPattern, combined);
      }
    }

    if (kcal == null || protein == null || carbs == null || fat == null) {
      final columnar = _extractColumnarMacros(lines);
      kcal ??= columnar.kcal;
      kj ??= columnar.kj;
      protein ??= columnar.protein;
      carbs ??= columnar.carbs;
      fat ??= columnar.fat;
    }

    servingGrams ??= _extractNumber(_parentheticalGramsPattern, rawText);

    if (kcal == null && kj != null && kj > 0) {
      kcal = kj / 4.184;
    }

    final macroCount =
        [protein, carbs, fat].where((v) => v != null).length;
    if (kcal == null || (macroCount == 0 && !hasHeader)) {
      return null;
    }

    final title = _extractExplicitFoodName(lines) ??
        _pickTitle(
          lines,
          skipPattern: RegExp(
            r'^(\s*(?:nutrition(?:\s*(?:facts|information))?|voedingswaarden?|energy|energie|calories|calorie[eë]n|kcal|total\s+fat|saturated\s+fat|saturates|fat|vetten|vet|total\s+carbohydrates?|carbohydrates?|carbs|koolhydraten|koolh\.?|sugars?|suikers?|fiber|fibre|vezels|protein|eiwitten|eiwit|salt|sodium|zout|per\s*100\s*(?:g|ml)?|per\s*(?:serving|portie|persoon)|serving\s*size|serving|portie|manual\s+entry.*)\s*:?\s*$|.*\d)',
            caseSensitive: false,
          ),
        ) ??
        'Nutrition Label';

    return FoodOcrResult(
      type: FoodOcrResultType.nutritionLabel,
      title: title,
      servingGrams: (servingGrams != null && servingGrams > 0)
          ? servingGrams
          : 100.0,
      kcal: kcal,
      proteinGrams: protein ?? 0.0,
      carbsGrams: carbs ?? 0.0,
      fatGrams: fat ?? 0.0,
      rawText: rawText,
    );
  }

  static Future<FoodOcrResult?> _tryParseRecipe(
    String rawText,
    List<String> lines,
    NutritionEstimator estimator,
  ) async {
    var servingsCount = 1;
    final servingsMatch = _servingsCountPattern.firstMatch(rawText);
    if (servingsMatch != null) {
      final rawCount = servingsMatch.group(1) ??
          servingsMatch.group(2) ??
          servingsMatch.group(3) ??
          servingsMatch.group(4) ??
          servingsMatch.group(5) ??
          '';
      final parsed = int.tryParse(rawCount);
      if (parsed != null && parsed > 1 && parsed <= 50) {
        servingsCount = parsed;
      }
    }

    // Collect header lines before Ingredients/Directions/Nutrition for explicit per-serving macros & title.
    final headerLines = <String>[];
    for (final line in lines) {
      if (_ingredientsHeaderPattern.hasMatch(line) ||
          _directionsHeaderPattern.hasMatch(line) ||
          _nutritionSectionHeaderPattern.hasMatch(line)) {
        break;
      }
      headerLines.add(line);
    }
    final headerText = headerLines.join(' ');
    var headerKcal = _extractNumber(_kcalPattern, headerText);
    var headerProtein =
        _extractNumber(_numberBeforeProteinPattern, headerText) ??
        _extractNumber(_proteinPattern, headerText);
    var headerCarbs =
        _extractNumber(_numberBeforeCarbsPattern, headerText) ??
        _extractNumber(_carbsPattern, headerText);
    var headerFat = _extractNumber(_numberBeforeFatPattern, headerText) ??
        _extractNumber(_fatPattern, headerText);

    if (headerKcal == null) {
      final nutritionIndex = lines.indexWhere(
        (l) => _nutritionSectionHeaderPattern.hasMatch(l),
      );
      if (nutritionIndex != -1) {
        final nutritionLines = lines.sublist(nutritionIndex);
        final nutritionBlock = _tryParseNutritionLabel(
          nutritionLines.join('\n'),
          nutritionLines,
        );
        if (nutritionBlock != null && nutritionBlock.kcal > 0) {
          headerKcal = nutritionBlock.kcal;
          headerProtein = nutritionBlock.proteinGrams;
          headerCarbs = nutritionBlock.carbsGrams;
          headerFat = nutritionBlock.fatGrams;
        }
      }
    }

    var sawIngredientsHeader = false;
    var inIngredientsSection = false;
    final matchedNames = <String>[];
    final rawIngredientLines = <String>[];
    var totalGrams = 0.0;
    var totalKcal = 0.0;
    var totalProtein = 0.0;
    var totalCarbs = 0.0;
    var totalFat = 0.0;

    for (final rawLine in lines) {
      if (_directionsHeaderPattern.hasMatch(rawLine) ||
          _nutritionSectionHeaderPattern.hasMatch(rawLine)) {
        break;
      }
      if (_ingredientsHeaderPattern.hasMatch(rawLine)) {
        sawIngredientsHeader = true;
        inIngredientsSection = true;
        continue;
      }

      final cleaned = rawLine
          .replaceFirst(RegExp(r'^\s*(?:[-•*·○◦▪▸–—□☐✓]|\d+[.)])\s+'), '')
          .replaceFirst(RegExp(r'^\s*o\s+(?=\d)', caseSensitive: false), '')
          .trim();
      if (cleaned.isEmpty) continue;
      if (_socialChromePattern.hasMatch(cleaned)) continue;
      if (inIngredientsSection && cleaned.endsWith(':')) continue;

      final normalized = _normalizeRecipeLine(cleaned);
      final hasQuantity = _quantityPattern.hasMatch(normalized);
      if (!hasQuantity && !inIngredientsSection) continue;

      if (inIngredientsSection) {
        rawIngredientLines.add(cleaned);
      }

      // Skip per-ingredient LLM estimation when header macros already exist.
      if (headerKcal != null && headerKcal > 0) {
        matchedNames.add(cleaned);
        continue;
      }

      final est = await estimator.estimate(foodName: normalized);
      if (est != null && est.matchKind != NutritionMatchKind.fallback) {
        matchedNames.add(est.cleanedTitle ?? est.matchedFoodName ?? cleaned);
        totalGrams += est.servingGrams;
        totalKcal += est.kcal;
        totalProtein += est.proteinGrams;
        totalCarbs += est.carbsGrams;
        totalFat += est.fatGrams;
      }
    }

    // Path 1: Explicit per-serving macros in recipe header (e.g. social-media recipe post).
    if (headerKcal != null &&
        headerKcal > 0 &&
        (sawIngredientsHeader || matchedNames.isNotEmpty)) {
      final headerTitle = _pickRecipeHeaderTitle(headerLines) ?? 'Recipe';
      final ingredientsList = matchedNames.isNotEmpty
          ? matchedNames
          : rawIngredientLines;
      final perServingGrams =
          totalGrams > 0 ? totalGrams / servingsCount : 350.0;

      return FoodOcrResult(
        type: FoodOcrResultType.recipe,
        title: headerTitle,
        servingGrams: perServingGrams * servingsCount,
        kcal: headerKcal * servingsCount,
        proteinGrams: (headerProtein ?? 0.0) * servingsCount,
        carbsGrams: (headerCarbs ?? 0.0) * servingsCount,
        fatGrams: (headerFat ?? 0.0) * servingsCount,
        rawText: rawText,
        matchedIngredients: List<String>.unmodifiable(ingredientsList),
        servingsCount: servingsCount,
      );
    }

    // Path 2: Summed ingredient estimates.
    final minMatches = sawIngredientsHeader ? 1 : 2;
    if (matchedNames.length < minMatches || totalKcal <= 0) {
      return null;
    }

    final title = _pickTitle(
          lines,
          skipPattern: _recipeChromeSkipPattern,
        ) ??
        'Recipe';

    return FoodOcrResult(
      type: FoodOcrResultType.recipe,
      title: title,
      servingGrams: totalGrams > 0 ? totalGrams : 100.0,
      kcal: totalKcal,
      proteinGrams: totalProtein,
      carbsGrams: totalCarbs,
      fatGrams: totalFat,
      rawText: rawText,
      matchedIngredients: List<String>.unmodifiable(matchedNames),
      servingsCount: servingsCount,
    );
  }

  static String? _pickRecipeHeaderTitle(List<String> headerLines) {
    for (final line in headerLines) {
      if (_socialChromePattern.hasMatch(line)) continue;
      if (_kcalPattern.hasMatch(line)) {
        final stripped = line.replaceFirst(_inlineMacroStripPattern, '').trim();
        if (stripped.length >= 2) return stripped;
      }
    }
    return _pickTitle(
      headerLines,
      skipPattern: _recipeChromeSkipPattern,
    );
  }

  static String _replaceUnicodeFractions(String input) {
    return input
        .replaceAllMapped(
          RegExp(r'(\d+)\s*½'),
          (m) => '${m.group(1)}.5',
        )
        .replaceAllMapped(
          RegExp(r'(\d+)\s*¼'),
          (m) => '${m.group(1)}.25',
        )
        .replaceAllMapped(
          RegExp(r'(\d+)\s*¾'),
          (m) => '${m.group(1)}.75',
        )
        .replaceAllMapped(
          RegExp(r'(\d+)\s+1/2\b'),
          (m) => '${m.group(1)}.5',
        )
        .replaceAllMapped(
          RegExp(r'(\d+)\s+1/4\b'),
          (m) => '${m.group(1)}.25',
        )
        .replaceAllMapped(
          RegExp(r'(\d+)\s+3/4\b'),
          (m) => '${m.group(1)}.75',
        )
        .replaceAll('½', '0.5')
        .replaceAll('¼', '0.25')
        .replaceAll('¾', '0.75')
        .replaceAll('⅓', '0.33')
        .replaceAll('⅔', '0.67')
        .replaceAll(RegExp(r'(?<!\d)1/2(?!\d)'), '0.5')
        .replaceAll(RegExp(r'(?<!\d)1/4(?!\d)'), '0.25')
        .replaceAll(RegExp(r'(?<!\d)3/4(?!\d)'), '0.75')
        .replaceAll(RegExp(r'(?<!\d)1/3(?!\d)'), '0.33')
        .replaceAll(RegExp(r'(?<!\d)2/3(?!\d)'), '0.67');
  }

  static String _normalizeRecipeLine(String line) {
    final withDecimals = _replaceUnicodeFractions(line);
    final unitMatch = _unitConversionPattern.firstMatch(withDecimals);
    if (unitMatch == null) return withDecimals;
    final amount = double.tryParse(unitMatch.group(1)!.replaceAll(',', '.'));
    final unit = unitMatch.group(2)!.toLowerCase();
    final ingredient = unitMatch.group(3)!.trim();
    if (amount == null || amount <= 0 || ingredient.isEmpty) {
      return withDecimals;
    }

    final gramsPerUnit = switch (unit) {
      'tbsp' || 'el' || 'eetlepel' || 'eetlepels' || 'eetl' || 'eetl.' =>
        15.0,
      'tsp' || 'tl' || 'theelepel' || 'theelepels' || 'theel' || 'theel.' =>
        5.0,
      'cup' || 'cups' => 240.0,
      'lb' || 'lbs' => 453.6,
      'oz' => 28.35,
      'dl' => 100.0,
      'cl' => 10.0,
      _ => 15.0,
    };
    final grams = (amount * gramsPerUnit).round();
    return '${grams}g $ingredient';
  }

  static ({double? kcal, double? kj, double? protein, double? carbs, double? fat})
      _extractColumnarMacros(List<String> lines) {
    double? kcal;
    double? kj;
    double? protein;
    double? carbs;
    double? fat;

    var i = 0;
    while (i < lines.length) {
      if (!_columnarLabelPattern.hasMatch(lines[i].trim())) {
        i++;
        continue;
      }
      final labels = <String>[];
      while (i < lines.length &&
          _columnarLabelPattern.hasMatch(lines[i].trim())) {
        labels.add(lines[i].trim().toLowerCase());
        i++;
      }
      if (labels.length < 2) continue;

      var valueStart = i;
      while (valueStart < lines.length &&
          !_columnarValuePattern.hasMatch(lines[valueStart].trim())) {
        if (valueStart - i >= 2) break;
        valueStart++;
      }

      final values = <({double val, String unit})>[];
      var j = valueStart;
      while (j < lines.length) {
        final match = _columnarValuePattern.firstMatch(lines[j].trim());
        if (match == null) break;
        final val = double.tryParse(match.group(1)!.replaceAll(',', '.'));
        if (val == null || !val.isFinite || val < 0) break;
        final unit = (match.group(2) ?? '').toLowerCase();
        values.add((val: val, unit: unit));
        j++;
      }

      if (values.length >= 2) {
        final count =
            labels.length < values.length ? labels.length : values.length;
        for (var k = 0; k < count; k++) {
          final label = labels[k];
          final entry = values[k];
          if (label == 'energie' ||
              label == 'energy' ||
              label == 'calories' ||
              label == 'calorieën' ||
              label == 'calorieen' ||
              label == 'kcal') {
            if (entry.unit == 'kj') {
              kj ??= entry.val;
            } else {
              kcal ??= entry.val;
            }
          } else if (label.startsWith('koolh') ||
              label.contains('carb')) {
            carbs ??= entry.val;
          } else if (label.startsWith('eiw') || label == 'protein') {
            protein ??= entry.val;
          } else if ((label.startsWith('vet') ||
                  label == 'fat' ||
                  label == 'total fat') &&
              !_saturatedFatPattern.hasMatch(label)) {
            fat ??= entry.val;
          }
        }
        i = j;
      }
    }

    return (kcal: kcal, kj: kj, protein: protein, carbs: carbs, fat: fat);
  }

  static double? _extractNumber(RegExp pattern, String text) {
    final match = pattern.firstMatch(text);
    if (match == null) return null;
    String? raw;
    for (var i = 1; i <= match.groupCount; i++) {
      final g = match.group(i);
      if (g != null && g.isNotEmpty) {
        raw = g.replaceAll(',', '.');
        break;
      }
    }
    if (raw == null) return null;
    final value = double.tryParse(raw);
    if (value == null || !value.isFinite || value < 0) return null;
    return value;
  }

  static String? _extractExplicitFoodName(List<String> lines) {
    for (var i = 0; i < lines.length; i++) {
      final match = _explicitFoodNamePattern.firstMatch(lines[i]);
      if (match == null) continue;
      final value = match.group(1)?.trim() ?? '';
      if (value.length >= 2) {
        return value;
      }
      if (value.isEmpty && i + 1 < lines.length) {
        final next = lines[i + 1].trim();
        if (next.length >= 2 && next.length <= 80) {
          return next;
        }
      }
    }
    return null;
  }

  static String? _pickTitle(
    List<String> lines, {
    required RegExp skipPattern,
  }) {
    for (final line in lines) {
      if (line.length < 2 || line.length > 80) continue;
      if (_socialChromePattern.hasMatch(line)) continue;
      if (skipPattern.hasMatch(line)) continue;
      return line;
    }
    return null;
  }
}
