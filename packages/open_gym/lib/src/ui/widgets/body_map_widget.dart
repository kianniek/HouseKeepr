import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show mapEquals;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_drawing/path_drawing.dart';

/// Interactive SVG-path muscle map ported from `openGym` `body-paths.js`.
///
/// Supports 20-muscle granularity, fractional credit (`1.0`/`0.4`/`0`),
/// custom per-muscle color maps (for Fatigue/Strength modes), and [compact]
/// mini-preview mode (side-by-side front & back silhouettes in Plan & Workout).
class BodyMapWidget extends StatefulWidget {
  const BodyMapWidget({
    super.key,
    required this.weeklySetsByBodyPart,
    this.muscleCredits,
    this.muscleColors,
    this.maxCredit = 15.0,
    this.compact = false,
    this.selectedMuscles,
    this.onToggleMuscle,
    this.showHeader = true,
  });

  final Map<String, int> weeklySetsByBodyPart;
  final Map<String, double>? muscleCredits;
  final Map<String, Color>? muscleColors;
  final double maxCredit;
  final bool compact;
  final Set<String>? selectedMuscles;
  final ValueChanged<String>? onToggleMuscle;
  final bool showHeader;

  /// Canonical 20-muscle definitions (`svgKey`, `label`, `rangeKey`).
  static const List<({String key, String label, String rangeKey})>
  twentyMuscles = <({String key, String label, String rangeKey})>[
    (key: 'chest', label: 'Chest', rangeKey: 'chest'),
    (key: 'serratus', label: 'Serratus', rangeKey: 'chest'),
    (key: 'deltoids', label: 'Shoulders', rangeKey: 'shoulders'),
    (key: 'trapezius', label: 'Traps', rangeKey: 'traps'),
    (key: 'upper-back', label: 'Upper Back', rangeKey: 'back'),
    (key: 'lats', label: 'Lats', rangeKey: 'back'),
    (key: 'lower-back', label: 'Lower Back', rangeKey: 'lower_back'),
    (key: 'biceps', label: 'Biceps', rangeKey: 'biceps'),
    (key: 'triceps', label: 'Triceps', rangeKey: 'triceps'),
    (key: 'forearm', label: 'Forearms', rangeKey: 'forearms'),
    (key: 'abs', label: 'Abs', rangeKey: 'abs'),
    (key: 'obliques', label: 'Obliques', rangeKey: 'abs'),
    (key: 'quadriceps', label: 'Quads', rangeKey: 'quads'),
    (key: 'hamstring', label: 'Hamstrings', rangeKey: 'hamstrings'),
    (key: 'gluteal', label: 'Glutes', rangeKey: 'glutes'),
    (key: 'adductors', label: 'Adductors', rangeKey: 'quads'),
    (key: 'hip-flexors', label: 'Hip Flexors', rangeKey: 'quads'),
    (key: 'calves', label: 'Calves', rangeKey: 'calves'),
    (key: 'tibialis', label: 'Tibialis', rangeKey: 'calves'),
    (key: 'neck', label: 'Neck', rangeKey: 'traps'),
  ];

  /// Maps raw exercise target/secondary/bodyPart strings to a canonical
  /// 20-muscle key.
  static String canonicalMuscleFor(String raw) {
    final s = raw.trim().toLowerCase().replaceAll('_', ' ');
    if (s.contains('serratus')) return 'serratus';
    if (s.contains('chest') || s.contains('pect')) return 'chest';
    if (s.contains('oblique')) return 'obliques';
    if (s.contains('ab') || s.contains('core') || s == 'waist') return 'abs';
    if (s.contains('bicep')) return 'biceps';
    if (s.contains('tricep')) return 'triceps';
    if (s.contains('forearm') || s == 'lower arms') return 'forearm';
    if (s.contains('delt') || s.contains('shoulder')) return 'deltoids';
    if (s.contains('trap')) return 'trapezius';
    if (s.contains('lat')) return 'lats';
    if (s.contains('lower back') || s.contains('erector')) return 'lower-back';
    if (s.contains('back') || s.contains('rhomboid')) return 'upper-back';
    if (s.contains('quad')) return 'quadriceps';
    if (s.contains('hamstring')) return 'hamstring';
    if (s.contains('adductor')) return 'adductors';
    if (s.contains('glute')) return 'gluteal';
    if (s.contains('hip flexor')) return 'hip-flexors';
    if (s.contains('tibialis')) return 'tibialis';
    if (s.contains('calv') || s.contains('calf') || s == 'lower legs') {
      return 'calves';
    }
    if (s.contains('neck')) return 'neck';
    if (s == 'upper arms') return 'biceps';
    if (s == 'upper legs') return 'quadriceps';
    return s;
  }

  /// Normalizes a map of raw muscle credits into canonical 20-muscle keys.
  static Map<String, double> aggregateCanonicalCredits(
    Map<String, double> rawCredits,
  ) {
    final out = <String, double>{};
    for (final entry in rawCredits.entries) {
      if (entry.value <= 0) continue;
      final canonical = canonicalMuscleFor(entry.key);
      out[canonical] = (out[canonical] ?? 0) + entry.value;
    }
    return out;
  }

  @override
  State<BodyMapWidget> createState() => _BodyMapWidgetState();
}

class _BodyMapWidgetState extends State<BodyMapWidget> {
  static Map<String, dynamic>? _cachedPaths;
  static final Map<int, Map<String, List<Path>>> _parsedPathsByView =
      <int, Map<String, List<Path>>>{};
  Map<String, dynamic>? _paths;
  String _sex = 'male';
  String _side = 'front';

  static Map<String, List<Path>> _parsedPartsFor(
    Map<String, dynamic> viewData,
  ) {
    final key = identityHashCode(viewData);
    final existing = _parsedPathsByView[key];
    if (existing != null) return existing;
    final parts = viewData['p'] as Map<String, dynamic>? ?? const {};
    final parsed = <String, List<Path>>{};
    for (final entry in parts.entries) {
      final list = entry.value as List<dynamic>? ?? const <dynamic>[];
      final paths = <Path>[];
      for (final pathStr in list) {
        if (pathStr is! String) continue;
        try {
          paths.add(parseSvgPathData(pathStr));
        } catch (_) {}
      }
      parsed[entry.key] = paths;
    }
    _parsedPathsByView[key] = parsed;
    return parsed;
  }

  @override
  void initState() {
    super.initState();
    _loadPaths();
  }

  Future<void> _loadPaths() async {
    if (_cachedPaths != null) {
      if (mounted) setState(() => _paths = _cachedPaths);
      return;
    }
    try {
      final raw = await rootBundle.loadString(
        'packages/open_gym/assets/body_paths.json',
      );
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        _cachedPaths = decoded;
        if (mounted) setState(() => _paths = decoded);
      }
    } catch (_) {
      // Asset unavailable in headless unit tests.
    }
  }

  static const Set<String> _inertParts = <String>{
    'head',
    'hair',
    'hands',
    'feet',
    'knees',
    'ankles',
  };

  double _creditForSvgKey(String muscleKey, Map<String, double> credits) {
    double best = credits[muscleKey] ?? 0;
    if (muscleKey == 'upper-back') {
      best = math.max(best, credits['lats'] ?? 0);
    }
    for (final entry in credits.entries) {
      if (BodyMapWidget.canonicalMuscleFor(entry.key) == muscleKey) {
        best = math.max(best, entry.value);
      }
    }
    return best;
  }

  double _heatForMuscle(String muscleKey) {
    if (_inertParts.contains(muscleKey)) return 0;
    final selected = widget.selectedMuscles;
    if (selected != null && selected.isNotEmpty) {
      return selected.contains(muscleKey) ? 0.95 : 0;
    }

    final credits = widget.muscleCredits;
    if (credits != null && credits.isNotEmpty) {
      final credit = _creditForSvgKey(muscleKey, credits);
      if (credit <= 0) return 0;
      return (credit / math.max(1.0, widget.maxCredit)).clamp(0.25, 1.0);
    }

    final sets = widget.weeklySetsByBodyPart;
    if (sets.isEmpty) return 0;

    int count = 0;
    switch (muscleKey) {
      case 'chest':
      case 'serratus':
        count = sets['chest'] ?? 0;
      case 'abs':
      case 'obliques':
        count = sets['waist'] ?? 0;
      case 'biceps':
      case 'triceps':
        count = sets['upper arms'] ?? 0;
      case 'forearm':
        count = (sets['lower arms'] ?? 0) + (sets['upper arms'] ?? 0) ~/ 2;
      case 'deltoids':
        count = sets['shoulders'] ?? 0;
      case 'trapezius':
      case 'upper-back':
      case 'lower-back':
        count = sets['back'] ?? 0;
      case 'quadriceps':
      case 'hamstring':
      case 'adductors':
      case 'gluteal':
      case 'hip-flexors':
        count = sets['upper legs'] ?? 0;
      case 'calves':
      case 'tibialis':
        count = sets['lower legs'] ?? 0;
      case 'neck':
        count = sets['neck'] ?? 0;
      default:
        count = 0;
    }
    if (count <= 0) return 0;
    return (count / 12.0).clamp(0.3, 1.0);
  }

  Color? _colorOverrideForMuscle(String muscleKey) {
    final map = widget.muscleColors;
    if (map == null || map.isEmpty) return null;
    if (map.containsKey(muscleKey)) return map[muscleKey];
    if (muscleKey == 'upper-back' && map.containsKey('lats')) {
      return map['lats'];
    }
    return null;
  }

  Widget _buildSingleFigure(
    Map<String, dynamic>? viewData,
    ColorScheme colorScheme, {
    double height = 260,
  }) {
    if (viewData == null) {
      return SizedBox(
        height: height,
        child: const Center(child: CircularProgressIndicator(strokeWidth: 2)),
      );
    }
    return SizedBox(
      height: height,
      width: double.infinity,
      child: GestureDetector(
        onTapDown: widget.onToggleMuscle == null
            ? null
            : (details) => _handleTap(details.localPosition, viewData, height),
        child: CustomPaint(
          painter: _BodyMapPainter(
            viewData: viewData,
            parsedParts: _parsedPartsFor(viewData),
            weeklySetsByBodyPart: widget.weeklySetsByBodyPart,
            muscleCredits: widget.muscleCredits,
            muscleColors: widget.muscleColors,
            baseColor: colorScheme.surfaceContainerHighest,
            outlineColor: colorScheme.outlineVariant,
            heatColor: colorScheme.primary,
            heatLookup: _heatForMuscle,
            colorOverrideLookup: _colorOverrideForMuscle,
            inertParts: _inertParts,
            selectedMuscles: widget.selectedMuscles ?? const <String>{},
          ),
        ),
      ),
    );
  }

  void _handleTap(
    Offset localPos,
    Map<String, dynamic> viewData,
    double height,
  ) {
    final onToggle = widget.onToggleMuscle;
    if (onToggle == null) return;
    final box = context.findRenderObject() as RenderBox?;
    final width = box?.size.width ?? 300;
    final vbParts = (viewData['vb'] as String? ?? '0 0 727 1280')
        .split(' ')
        .map((e) => double.tryParse(e) ?? 0)
        .toList();
    if (vbParts.length != 4 || vbParts[2] <= 0 || vbParts[3] <= 0) return;

    final vbX = vbParts[0];
    final vbY = vbParts[1];
    final vbW = vbParts[2];
    final vbH = vbParts[3];
    final scale = (width / vbW) < (height / vbH)
        ? (width / vbW)
        : (height / vbH);
    final dx = (width - vbW * scale) / 2 - vbX * scale;
    final dy = (height - vbH * scale) / 2 - vbY * scale;

    final svgPoint = Offset(
      (localPos.dx - dx) / scale,
      (localPos.dy - dy) / scale,
    );

    final parsedParts = _parsedPartsFor(viewData);
    for (final entry in parsedParts.entries) {
      if (_inertParts.contains(entry.key)) continue;
      for (final path in entry.value) {
        if (path.contains(svgPoint)) {
          onToggle(entry.key);
          return;
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final frontData = _paths?[_sex]?['front'] as Map<String, dynamic>?;
    final backData = _paths?[_sex]?['back'] as Map<String, dynamic>?;

    if (widget.compact) {
      if (frontData == null || backData == null) {
        return const SizedBox(width: 56, height: 48);
      }
      return SizedBox(
        width: 64,
        height: 52,
        child: Row(
          children: <Widget>[
            Expanded(
              child: CustomPaint(
                size: const Size(30, 52),
                painter: _BodyMapPainter(
                  viewData: frontData,
                  parsedParts: _parsedPartsFor(frontData),
                  weeklySetsByBodyPart: widget.weeklySetsByBodyPart,
                  muscleCredits: widget.muscleCredits,
                  muscleColors: widget.muscleColors,
                  baseColor: colorScheme.surfaceContainerHighest,
                  outlineColor: colorScheme.outlineVariant,
                  heatColor: colorScheme.primary,
                  heatLookup: _heatForMuscle,
                  colorOverrideLookup: _colorOverrideForMuscle,
                  inertParts: _inertParts,
                  selectedMuscles: const <String>{},
                ),
              ),
            ),
            const SizedBox(width: 2),
            Expanded(
              child: CustomPaint(
                size: const Size(30, 52),
                painter: _BodyMapPainter(
                  viewData: backData,
                  parsedParts: _parsedPartsFor(backData),
                  weeklySetsByBodyPart: widget.weeklySetsByBodyPart,
                  muscleCredits: widget.muscleCredits,
                  muscleColors: widget.muscleColors,
                  baseColor: colorScheme.surfaceContainerHighest,
                  outlineColor: colorScheme.outlineVariant,
                  heatColor: colorScheme.primary,
                  heatLookup: _heatForMuscle,
                  colorOverrideLookup: _colorOverrideForMuscle,
                  inertParts: _inertParts,
                  selectedMuscles: const <String>{},
                ),
              ),
            ),
          ],
        ),
      );
    }

    final viewData = _side == 'front' ? frontData : backData;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            if (widget.showHeader)
              Row(
                children: <Widget>[
                  Text('Muscle Map', style: theme.textTheme.titleMedium),
                  const Spacer(),
                  SegmentedButton<String>(
                    segments: const <ButtonSegment<String>>[
                      ButtonSegment<String>(
                        value: 'front',
                        label: Text('Front'),
                      ),
                      ButtonSegment<String>(value: 'back', label: Text('Back')),
                    ],
                    selected: <String>{_side},
                    onSelectionChanged: (s) => setState(() => _side = s.first),
                  ),
                ],
              ),
            if (widget.showHeader) const SizedBox(height: 8),
            Row(
              mainAxisAlignment: MainAxisAlignment.end,
              children: <Widget>[
                if (!widget.showHeader)
                  SegmentedButton<String>(
                    segments: const <ButtonSegment<String>>[
                      ButtonSegment<String>(
                        value: 'front',
                        label: Text('Front'),
                      ),
                      ButtonSegment<String>(value: 'back', label: Text('Back')),
                    ],
                    selected: <String>{_side},
                    onSelectionChanged: (s) => setState(() => _side = s.first),
                  ),
                const Spacer(),
                ChoiceChip(
                  label: Text(_sex == 'male' ? 'Male' : 'Female'),
                  selected: true,
                  onSelected: (_) =>
                      setState(() => _sex = _sex == 'male' ? 'female' : 'male'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            _buildSingleFigure(viewData, colorScheme),
          ],
        ),
      ),
    );
  }
}

class _BodyMapPainter extends CustomPainter {
  _BodyMapPainter({
    required this.viewData,
    required this.parsedParts,
    required this.weeklySetsByBodyPart,
    required this.muscleCredits,
    required this.muscleColors,
    required this.baseColor,
    required this.outlineColor,
    required this.heatColor,
    required this.heatLookup,
    required this.colorOverrideLookup,
    required this.inertParts,
    required this.selectedMuscles,
  });

  final Map<String, dynamic> viewData;
  final Map<String, List<Path>> parsedParts;
  final Map<String, int> weeklySetsByBodyPart;
  final Map<String, double>? muscleCredits;
  final Map<String, Color>? muscleColors;
  final Color baseColor;
  final Color outlineColor;
  final Color heatColor;
  final double Function(String) heatLookup;
  final Color? Function(String) colorOverrideLookup;
  final Set<String> inertParts;
  final Set<String> selectedMuscles;

  @override
  void paint(Canvas canvas, Size size) {
    final vbParts = (viewData['vb'] as String? ?? '0 0 727 1280')
        .split(' ')
        .map((e) => double.tryParse(e) ?? 0)
        .toList();
    if (vbParts.length != 4 || vbParts[2] <= 0 || vbParts[3] <= 0) return;

    final vbX = vbParts[0];
    final vbY = vbParts[1];
    final vbW = vbParts[2];
    final vbH = vbParts[3];

    final scale = (size.width / vbW) < (size.height / vbH)
        ? (size.width / vbW)
        : (size.height / vbH);
    final dx = (size.width - vbW * scale) / 2 - vbX * scale;
    final dy = (size.height - vbH * scale) / 2 - vbY * scale;

    canvas.save();
    canvas.translate(dx, dy);
    canvas.scale(scale);

    final strokePaint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.5 / scale
      ..color = outlineColor;

    for (final entry in parsedParts.entries) {
      final muscleKey = entry.key;
      final heat = heatLookup(muscleKey);
      final overrideColor = colorOverrideLookup(muscleKey);
      final isSelected = selectedMuscles.contains(muscleKey);
      final fillColor = inertParts.contains(muscleKey)
          ? baseColor.withValues(alpha: 0.7)
          : (overrideColor ??
                (heat > 0 ? heatColor.withValues(alpha: heat) : baseColor));
      final fillPaint = Paint()
        ..style = PaintingStyle.fill
        ..color = fillColor;

      final activeStroke = isSelected
          ? (Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = 3.0 / scale
              ..color = heatColor)
          : strokePaint;

      for (final path in entry.value) {
        canvas.drawPath(path, fillPaint);
        canvas.drawPath(path, activeStroke);
      }
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _BodyMapPainter oldDelegate) {
    return oldDelegate.viewData != viewData ||
        oldDelegate.heatColor != heatColor ||
        oldDelegate.baseColor != baseColor ||
        oldDelegate.selectedMuscles != selectedMuscles ||
        !mapEquals(oldDelegate.muscleCredits, muscleCredits) ||
        !mapEquals(oldDelegate.muscleColors, muscleColors) ||
        !mapEquals(oldDelegate.weeklySetsByBodyPart, weeklySetsByBodyPart);
  }
}
