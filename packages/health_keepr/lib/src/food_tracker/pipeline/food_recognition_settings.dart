import 'package:flutter/foundation.dart';

/// Persisted settings controlling the hybrid food recognition pipeline.
@immutable
class FoodRecognitionSettings {
  const FoodRecognitionSettings({
    this.cloudLookupEnabled = true,
    this.confirmationConfidenceThreshold = 0.72,
    this.preferVlmVision = true,
    this.plateDiameterCm = defaultPlateDiameterCm,
  });

  static const double defaultPlateDiameterCm = 26.0;

  factory FoodRecognitionSettings.fromJson(Map<String, dynamic> json) {
    final rawCloud = json['cloudLookupEnabled'];
    final rawThreshold = json['confirmationConfidenceThreshold'];
    final rawPreferVlm = json['preferVlmVision'];
    final rawPlate = json['plateDiameterCm'];
    return FoodRecognitionSettings(
      cloudLookupEnabled: rawCloud is bool ? rawCloud : true,
      confirmationConfidenceThreshold:
          rawThreshold is num && rawThreshold.isFinite
          ? rawThreshold.toDouble().clamp(0.1, 0.99)
          : 0.72,
      preferVlmVision: rawPreferVlm is bool ? rawPreferVlm : true,
      plateDiameterCm: rawPlate is num && rawPlate.isFinite
          ? rawPlate.toDouble().clamp(15.0, 40.0)
          : defaultPlateDiameterCm,
    );
  }

  /// Whether online lookups (Open Food Facts / USDA FDC) may be attempted.
  final bool cloudLookupEnabled;

  /// Predictions below this score trigger `needsUserConfirmation = true`.
  final double confirmationConfidenceThreshold;

  /// Whether to try a configured remote VLM/detector before offline LiteRT.
  final bool preferVlmVision;

  /// Reference plate diameter in centimeters for 2D RGB portion calibration.
  final double plateDiameterCm;

  FoodRecognitionSettings copyWith({
    bool? cloudLookupEnabled,
    double? confirmationConfidenceThreshold,
    bool? preferVlmVision,
    double? plateDiameterCm,
  }) {
    return FoodRecognitionSettings(
      cloudLookupEnabled: cloudLookupEnabled ?? this.cloudLookupEnabled,
      confirmationConfidenceThreshold:
          confirmationConfidenceThreshold != null &&
              confirmationConfidenceThreshold.isFinite
          ? confirmationConfidenceThreshold.clamp(0.1, 0.99)
          : this.confirmationConfidenceThreshold,
      preferVlmVision: preferVlmVision ?? this.preferVlmVision,
      plateDiameterCm: plateDiameterCm != null && plateDiameterCm.isFinite
          ? plateDiameterCm.clamp(15.0, 40.0)
          : this.plateDiameterCm,
    );
  }

  Map<String, dynamic> toJson() => <String, dynamic>{
    'cloudLookupEnabled': cloudLookupEnabled,
    'confirmationConfidenceThreshold': confirmationConfidenceThreshold,
    'preferVlmVision': preferVlmVision,
    'plateDiameterCm': plateDiameterCm,
  };

  @override
  bool operator ==(Object other) {
    if (identical(this, other)) return true;
    return other is FoodRecognitionSettings &&
        other.cloudLookupEnabled == cloudLookupEnabled &&
        other.confirmationConfidenceThreshold ==
            confirmationConfidenceThreshold &&
        other.preferVlmVision == preferVlmVision &&
        other.plateDiameterCm == plateDiameterCm;
  }

  @override
  int get hashCode => Object.hash(
    cloudLookupEnabled,
    confirmationConfidenceThreshold,
    preferVlmVision,
    plateDiameterCm,
  );
}
