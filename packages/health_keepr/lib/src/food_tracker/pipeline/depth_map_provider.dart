import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import 'portion_estimator.dart';

/// Contract for acquiring an optional per-pixel depth map (e.g., ARCore Depth API).
abstract class DepthMapProvider {
  /// Returns `true` if the current device supports depth capture.
  Future<bool> isSupported();

  /// Captures the latest depth map, or `null` when unavailable/unsupported.
  Future<DepthMapData?> captureDepthMap();
}

/// Default [DepthMapProvider] backed by `housekeepr/arcore_depth` on Android.
///
/// Degrades gracefully to `null` when the native ARCore Depth channel is absent
/// or the device does not support depth sensing.
class MethodChannelDepthMapProvider implements DepthMapProvider {
  MethodChannelDepthMapProvider({MethodChannel? channel})
    : _channel = channel ?? const MethodChannel('housekeepr/arcore_depth');

  final MethodChannel _channel;

  bool get _isAndroid =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.android;

  @override
  Future<bool> isSupported() async {
    if (!_isAndroid) return false;
    try {
      return await _channel.invokeMethod<bool>('isSupported') ?? false;
    } on MissingPluginException {
      return false;
    } on PlatformException {
      return false;
    }
  }

  @override
  Future<DepthMapData?> captureDepthMap() async {
    if (!_isAndroid) return null;
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'captureDepthMap',
      );
      if (raw == null) return null;
      final width = (raw['width'] as num?)?.toInt() ?? 0;
      final height = (raw['height'] as num?)?.toInt() ?? 0;
      final rawDepth = raw['depthMeters'];
      if (width <= 0 || height <= 0 || rawDepth is! List) return null;
      final depthMeters = rawDepth
          .whereType<num>()
          .map((n) => n.toDouble())
          .where((d) => d.isFinite && d > 0)
          .toList(growable: false);
      if (depthMeters.isEmpty) return null;
      return DepthMapData(
        width: width,
        height: height,
        depthMeters: depthMeters,
      );
    } on MissingPluginException {
      return null;
    } on PlatformException {
      return null;
    }
  }
}
