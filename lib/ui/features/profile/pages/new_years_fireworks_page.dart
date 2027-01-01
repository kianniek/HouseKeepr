import 'dart:async';
import 'dart:math';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_fireworks/flutter_fireworks.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../../services/app_haptics.dart';

class FireworkPalette {
  const FireworkPalette({
    required this.name,
    required this.colors,
    required this.rocketColor,
  });

  final String name;
  final List<Color> colors;
  final Color rocketColor;
}

const List<Color> kNewYearsFireworksPalette = <Color>[
  Color(0xFFFFD54F),
  Color(0xFFFFB300),
  Color(0xFFFFF8E1),
  Color(0xFFF7E7CE),
  Color(0xFFFFE082),
  Color(0xFFE57373),
  Color(0xFF64B5F6),
];

const List<FireworkPalette> kFireworkPalettes = <FireworkPalette>[
  FireworkPalette(
    name: 'Classic Gold',
    colors: kNewYearsFireworksPalette,
    rocketColor: Color(0xFFF7E7CE),
  ),
  FireworkPalette(
    name: 'Vibrant Festival',
    colors: <Color>[
      Color(0xFFFF5252),
      Color(0xFFFFAB40),
      Color(0xFFFFEE58),
      Color(0xFF69F0AE),
      Color(0xFF40C4FF),
      Color(0xFFE040FB),
    ],
    rocketColor: Color(0xFFFFFFFF),
  ),
  FireworkPalette(
    name: 'Winter Ice',
    colors: <Color>[
      Color(0xFFE3F2FD),
      Color(0xFF90CAF9),
      Color(0xFF42A5F5),
      Color(0xFFB39DDB),
      Color(0xFFCFD8DC),
      Color(0xFF80DEEA),
    ],
    rocketColor: Color(0xFFE3F2FD),
  ),
  FireworkPalette(
    name: 'Neon Sunset',
    colors: <Color>[
      Color(0xFFFF6E40),
      Color(0xFFFF4081),
      Color(0xFFFFD740),
      Color(0xFFEA80FC),
      Color(0xFF7C4DFF),
      Color(0xFFFFF59D),
    ],
    rocketColor: Color(0xFFFF80AB),
  ),
  FireworkPalette(
    name: 'Emerald & Gold',
    colors: <Color>[
      Color(0xFF00E676),
      Color(0xFF69F0AE),
      Color(0xFFFFD54F),
      Color(0xFFF7E7CE),
      Color(0xFFFFF8E1),
      Color(0xFF26A69A),
    ],
    rocketColor: Color(0xFFFFE082),
  ),
];

Duration? durationUntilNextNewYear(DateTime localNow) {
  if (localNow.month == DateTime.january &&
      localNow.day == 1 &&
      localNow.hour < 1) {
    return null;
  }
  final nextNewYear = DateTime(localNow.year + 1, DateTime.january, 1);
  return nextNewYear.difference(localNow);
}

bool isNetherlandsFireworksWindow(DateTime localNow) {
  final isDec31Evening =
      localNow.month == DateTime.december &&
      localNow.day == 31 &&
      localNow.hour >= 18;
  final isJan1EarlyMorning =
      localNow.month == DateTime.january &&
      localNow.day == 1 &&
      localNow.hour < 2;
  return isDec31Evening || isJan1EarlyMorning;
}

String formatNewYearsCountdown(Duration remaining) {
  final safe = remaining.isNegative ? Duration.zero : remaining;
  final days = safe.inDays;
  final hours = safe.inHours.remainder(24);
  final minutes = safe.inMinutes.remainder(60);
  final seconds = safe.inSeconds.remainder(60);

  String twoDigits(int n) => n.toString().padLeft(2, '0');

  if (days >= 1) {
    return '${twoDigits(days)}:${twoDigits(hours)}:${twoDigits(minutes)}:${twoDigits(seconds)}';
  }
  return '${twoDigits(hours)}:${twoDigits(minutes)}:${twoDigits(seconds)}';
}

class NewYearsFireworksPage extends StatefulWidget {
  const NewYearsFireworksPage({super.key, this.nowProvider});

  final DateTime Function()? nowProvider;

  @override
  State<NewYearsFireworksPage> createState() => _NewYearsFireworksPageState();
}

class _NewYearsFireworksPageState extends State<NewYearsFireworksPage> {
  final Random _random = Random();
  late final FireworksController _controller = FireworksController(
    colors: kNewYearsFireworksPalette,
    rocketColor: const Color(0xFFF7E7CE),
    minExplosionDuration: 1.2,
    maxExplosionDuration: 2.8,
    minParticleCount: 110,
    maxParticleCount: 220,
    fadeOutDuration: 0.45,
  );

  Timer? _countdownTimer;
  Timer? _launchTimer;
  Timer? _hintTimer;
  Timer? _paletteLabelTimer;
  final List<Timer> _burstTimers = <Timer>[];

  late DateTime _now;
  int _paletteIndex = 0;
  bool _showExitHint = true;
  bool _showPaletteLabel = false;
  bool _fireworksReady = false;

  final Map<int, Offset> _pointerDownPositions = <int, Offset>{};
  int _maxPointersInGesture = 0;
  DateTime? _gestureStartTime;
  bool _pointerMovedTooFar = false;
  bool _suppressSingleTap = false;

  FireworkPalette get _currentPalette => kFireworkPalettes[_paletteIndex];

  DateTime _currentTime() => widget.nowProvider?.call() ?? DateTime.now();

  bool get _isNewYear => durationUntilNextNewYear(_now) == null;

  bool get _fireworksAllowed => isNetherlandsFireworksWindow(_now);

  @override
  void initState() {
    super.initState();
    _now = _currentTime();
    _enterFullscreenAndWakelock();

    _countdownTimer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final wasAllowed = _fireworksAllowed;
      final nextNow = _currentTime();
      final isAllowed = isNetherlandsFireworksWindow(nextNow);
      setState(() {
        _now = nextNow;
      });
      if (_fireworksReady && isAllowed && !wasAllowed) {
        _fireSinglePaletteRocket();
        _scheduleNextLaunch();
      } else if (!isAllowed && wasAllowed) {
        _cancelFireworkTimers();
      }
    });

    _hintTimer = Timer(const Duration(seconds: 3), () {
      if (!mounted) return;
      setState(() {
        _showExitHint = false;
      });
    });

    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      _fireworksReady = true;
      if (_fireworksAllowed) {
        _fireSinglePaletteRocket();
        _scheduleNextLaunch();
      }
    });
  }

  void _cancelFireworkTimers() {
    _launchTimer?.cancel();
    _launchTimer = null;
    for (final timer in _burstTimers) {
      timer.cancel();
    }
    _burstTimers.clear();
  }

  @override
  void dispose() {
    _countdownTimer?.cancel();
    _hintTimer?.cancel();
    _paletteLabelTimer?.cancel();
    _cancelFireworkTimers();
    _exitFullscreenAndWakelock();
    super.dispose();
  }

  void _enterFullscreenAndWakelock() {
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.immersiveSticky,
      ).catchError((_) {}),
    );
    unawaited(WakelockPlus.enable().catchError((_) {}));
  }

  void _exitFullscreenAndWakelock() {
    unawaited(
      SystemChrome.setEnabledSystemUIMode(
        SystemUiMode.edgeToEdge,
      ).catchError((_) {}),
    );
    unawaited(WakelockPlus.disable().catchError((_) {}));
  }

  Color _pickPaletteColor() {
    final colors = _currentPalette.colors;
    return colors[_random.nextInt(colors.length)];
  }

  void _fireSinglePaletteRocket() {
    if (!mounted || !_fireworksReady || !_fireworksAllowed) return;
    _controller.fireSingleRocket(
      color: _pickPaletteColor(),
      rocketColor: _currentPalette.rocketColor,
    );
  }

  void _cyclePalette() {
    AppHaptics.instance.segmentTick();
    setState(() {
      _paletteIndex = (_paletteIndex + 1) % kFireworkPalettes.length;
      _showPaletteLabel = true;
    });
    _paletteLabelTimer?.cancel();
    _paletteLabelTimer = Timer(const Duration(seconds: 2), () {
      if (!mounted) return;
      setState(() {
        _showPaletteLabel = false;
      });
    });
    _fireSinglePaletteRocket();
  }

  void _onPointerDown(PointerDownEvent event) {
    if (_pointerDownPositions.isEmpty) {
      _maxPointersInGesture = 0;
      _pointerMovedTooFar = false;
      _gestureStartTime = DateTime.now();
      _suppressSingleTap = false;
    }
    _pointerDownPositions[event.pointer] = event.position;
    if (_pointerDownPositions.length > _maxPointersInGesture) {
      _maxPointersInGesture = _pointerDownPositions.length;
    }
    if (_maxPointersInGesture >= 2) {
      _suppressSingleTap = true;
    }
  }

  void _onPointerMove(PointerMoveEvent event) {
    final start = _pointerDownPositions[event.pointer];
    if (start != null && (event.position - start).distance > 24.0) {
      _pointerMovedTooFar = true;
    }
  }

  void _onPointerUpOrCancel(PointerEvent event, {required bool cancelled}) {
    _pointerDownPositions.remove(event.pointer);
    if (cancelled) {
      _pointerMovedTooFar = true;
    }
    if (_pointerDownPositions.isEmpty) {
      final startTime = _gestureStartTime;
      final isQuickTap =
          startTime != null &&
          DateTime.now().difference(startTime) <
              const Duration(milliseconds: 500);
      if (_maxPointersInGesture == 2 && !_pointerMovedTooFar && isQuickTap) {
        _cyclePalette();
      }
      _gestureStartTime = null;
    }
  }

  void _scheduleBurst(int count, {required int maxStaggerMs}) {
    for (var i = 0; i < count; i++) {
      final delayMs = i == 0 ? 0 : _random.nextInt(maxStaggerMs) + 120 * i;
      if (delayMs == 0) {
        _fireSinglePaletteRocket();
      } else {
        late final Timer timer;
        timer = Timer(Duration(milliseconds: delayMs), () {
          _burstTimers.remove(timer);
          _fireSinglePaletteRocket();
        });
        _burstTimers.add(timer);
      }
    }
  }

  void _scheduleNextLaunch() {
    _launchTimer?.cancel();
    if (!mounted || !_fireworksAllowed) return;

    final int delayMs;
    if (_isNewYear) {
      delayMs = 550 + _random.nextInt(551);
    } else {
      delayMs = 1200 + _random.nextInt(1001);
    }

    _launchTimer = Timer(Duration(milliseconds: delayMs), () {
      if (!mounted) return;
      if (_isNewYear) {
        final burstCount = 2 + _random.nextInt(3);
        _scheduleBurst(burstCount, maxStaggerMs: 280);
      } else {
        final isBurst = _random.nextDouble() < 0.22;
        if (isBurst) {
          final burstCount = 2 + _random.nextInt(2);
          _scheduleBurst(burstCount, maxStaggerMs: 320);
        } else {
          _fireSinglePaletteRocket();
        }
      }
      _scheduleNextLaunch();
    });
  }

  void _handleTap() {
    if (_suppressSingleTap) {
      _suppressSingleTap = false;
      return;
    }
    _fireSinglePaletteRocket();
  }

  void _handleLongPressExit() {
    AppHaptics.instance.longPress();
    if (!mounted) return;
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    final remaining = durationUntilNextNewYear(_now);

    return Scaffold(
      backgroundColor: const Color(0xFF030510),
      body: Listener(
        behavior: HitTestBehavior.translucent,
        onPointerDown: _onPointerDown,
        onPointerMove: _onPointerMove,
        onPointerUp: (e) => _onPointerUpOrCancel(e, cancelled: false),
        onPointerCancel: (e) => _onPointerUpOrCancel(e, cancelled: true),
        child: GestureDetector(
          key: const Key('new_years_fireworks_gesture_area'),
          behavior: HitTestBehavior.opaque,
          onTap: _handleTap,
          onLongPress: _handleLongPressExit,
          child: DecoratedBox(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: <Color>[
                  Color(0xFF030510),
                  Color(0xFF070B1E),
                  Color(0xFF0D1229),
                ],
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: <Widget>[
                if (_fireworksAllowed)
                  FireworksDisplay(controller: _controller),
                SafeArea(
                  child: Align(
                    alignment: Alignment.bottomCenter,
                    child: Padding(
                      padding: const EdgeInsets.only(bottom: 32),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          AnimatedOpacity(
                            opacity: _showPaletteLabel ? 0.9 : 0.0,
                            duration: const Duration(milliseconds: 350),
                            curve: Curves.easeOut,
                            child: Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 4,
                                ),
                                decoration: BoxDecoration(
                                  color: Colors.black.withValues(alpha: 0.45),
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.16),
                                  ),
                                ),
                                child: Text(
                                  _currentPalette.name,
                                  key: const Key('new_years_palette_label'),
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 12,
                                    letterSpacing: 0.5,
                                  ),
                                ),
                              ),
                            ),
                          ),
                          if (remaining == null)
                            Text(
                              'Happy New Year ${_now.year}!',
                              key: const Key('new_years_celebration_text'),
                              style: const TextStyle(
                                color: Color(0xFFFFE082),
                                fontSize: 28,
                                fontWeight: FontWeight.w600,
                                letterSpacing: 0.8,
                                shadows: <Shadow>[
                                  Shadow(
                                    color: Color(0x99FFB300),
                                    blurRadius: 18,
                                  ),
                                ],
                              ),
                            )
                          else
                            Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 16,
                                vertical: 8,
                              ),
                              decoration: BoxDecoration(
                                color: Colors.black.withValues(alpha: 0.35),
                                borderRadius: BorderRadius.circular(20),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.12),
                                ),
                              ),
                              child: Text(
                                formatNewYearsCountdown(remaining),
                                key: const Key('new_years_countdown_text'),
                                style: const TextStyle(
                                  color: Color(0xFFF7E7CE),
                                  fontSize: 22,
                                  fontWeight: FontWeight.w500,
                                  letterSpacing: 1.5,
                                  fontFeatures: <FontFeature>[
                                    FontFeature.tabularFigures(),
                                  ],
                                ),
                              ),
                            ),
                          const SizedBox(height: 10),
                          AnimatedOpacity(
                            opacity: _showExitHint ? 0.65 : 0.0,
                            duration: const Duration(milliseconds: 700),
                            curve: Curves.easeOut,
                            child: const Text(
                              'Long press to exit',
                              key: Key('new_years_exit_hint'),
                              style: TextStyle(
                                color: Colors.white,
                                fontSize: 12,
                                letterSpacing: 0.4,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
