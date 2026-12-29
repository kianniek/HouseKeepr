import 'package:flutter/foundation.dart';

import '../ml/food_classifier.dart';
import '../models/food_prediction.dart';

/// Normalized bounding box (`0.0–1.0` relative to image width/height).
@immutable
class NormalizedBoundingBox {
  const NormalizedBoundingBox({
    required this.left,
    required this.top,
    required this.width,
    required this.height,
  });

  final double left;
  final double top;
  final double width;
  final double height;

  double get areaFraction =>
      (width.clamp(0.0, 1.0) * height.clamp(0.0, 1.0)).clamp(0.0, 1.0);
}

/// Detected vessel hint for 2D RGB portion heuristics.
enum FoodVesselType { plate, shallowBowl, deepBowl, cup, unknown }

/// A single food item detected on a plate/image by a [VisionProvider].
@immutable
class DetectedFoodRegion {
  const DetectedFoodRegion({
    required this.label,
    required this.confidence,
    this.boundingBox,
    this.vesselType = FoodVesselType.unknown,
    this.estimatedGramsHint,
    this.source = 'vision',
    this.rawIndex = -1,
    this.alternatives = const <FoodPrediction>[],
  });

  final String label;
  final double confidence;
  final NormalizedBoundingBox? boundingBox;
  final FoodVesselType vesselType;
  final double? estimatedGramsHint;
  final String source;
  final int rawIndex;
  final List<FoodPrediction> alternatives;
}

/// Stage-1 contract for detecting/classifying one or more foods in an image.
abstract class VisionProvider {
  Future<List<DetectedFoodRegion>> detectFoods(
    Uint8List imageBytes, {
    int maxItems = 5,
  });
}

/// Adapts the existing offline single-label [FoodClassifier] (LiteRT) into a
/// [VisionProvider] so offline-first behavior is preserved.
class LiteRtVisionProvider implements VisionProvider {
  LiteRtVisionProvider(this._classifier);

  final FoodClassifier _classifier;

  @override
  Future<List<DetectedFoodRegion>> detectFoods(
    Uint8List imageBytes, {
    int maxItems = 5,
  }) async {
    final predictions = await _classifier.classifyImageBytes(
      imageBytes,
      topK: maxItems,
    );
    if (predictions.isEmpty) return const <DetectedFoodRegion>[];

    final top = predictions.first;
    final vessel = _inferVesselFromLabel(top.label);
    return <DetectedFoodRegion>[
      DetectedFoodRegion(
        label: top.label,
        confidence: top.confidence,
        vesselType: vessel,
        source: 'litert',
        rawIndex: top.rawIndex,
        alternatives: predictions,
      ),
    ];
  }

  static FoodVesselType _inferVesselFromLabel(String label) {
    final lower = label.toLowerCase();
    if (RegExp(
      r'\b(soup|ramen|pho|stew|chowder|chili|curry|broth|cereal|oatmeal|porridge)\b',
    ).hasMatch(lower)) {
      return FoodVesselType.deepBowl;
    }
    if (RegExp(
      r'\b(salad|slaw|poke|buddha\s+bowl|rice\s+bowl|bowl)\b',
    ).hasMatch(lower)) {
      return FoodVesselType.shallowBowl;
    }
    if (RegExp(
      r'\b(coffee|tea|latte|smoothie|juice|shake|drink)\b',
    ).hasMatch(lower)) {
      return FoodVesselType.cup;
    }
    return FoodVesselType.plate;
  }
}

/// Tries an optional [remoteProvider] (e.g., VLM / multi-item detector) first
/// when [preferRemote] is `true`, and falls back seamlessly to [fallbackProvider].
class CompositeVisionProvider implements VisionProvider {
  CompositeVisionProvider({
    this.remoteProvider,
    required this.fallbackProvider,
    this.preferRemote = true,
  });

  final VisionProvider? remoteProvider;
  final VisionProvider fallbackProvider;
  final bool preferRemote;

  @override
  Future<List<DetectedFoodRegion>> detectFoods(
    Uint8List imageBytes, {
    int maxItems = 5,
  }) async {
    final remote = remoteProvider;
    if (preferRemote && remote != null) {
      try {
        final results = await remote.detectFoods(
          imageBytes,
          maxItems: maxItems,
        );
        if (results.isNotEmpty) {
          return results;
        }
      } catch (_) {
        // Fall back to offline LiteRT classifier.
      }
    }
    return fallbackProvider.detectFoods(imageBytes, maxItems: maxItems);
  }
}
