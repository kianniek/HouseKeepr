part of 'food_tracker_screen.dart';

class _CalorieZoneBar extends StatelessWidget {
  const _CalorieZoneBar({required this.summary});

  final DailyNutritionSummary summary;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final brightness = theme.brightness;
    final zoneMin = summary.kcalZoneMin;
    final zoneMax = summary.kcalZoneMax;
    final total = summary.totalKcal;

    final isUnder = summary.isUnderTarget;
    final isOnTarget = summary.isOnTarget;
    final isOver = summary.isOverTarget;

    final onTargetColor = FoodSnapTheme.statusColorForDark(
      FoodSnapTheme.success,
      brightness,
    );
    final activeBarColor = isOver
        ? colorScheme.error
        : isOnTarget
        ? onTargetColor
        : colorScheme.primary;

    final double underFill = zoneMin > 0
        ? (total / zoneMin).clamp(0.0, 1.0)
        : 0.0;
    final double onTargetFill = total <= zoneMin
        ? 0.0
        : (zoneMax > zoneMin
              ? ((total - zoneMin) / (zoneMax - zoneMin)).clamp(0.0, 1.0)
              : 1.0);
    final double overRange = (zoneMax * 0.25).clamp(100.0, 500.0);
    final double overFill = total <= zoneMax
        ? 0.0
        : ((total - zoneMax) / overRange).clamp(0.0, 1.0);

    final trackBg = colorScheme.surfaceContainerHighest;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        LayoutBuilder(
          builder: (context, constraints) {
            final width = constraints.maxWidth;
            return SizedBox(
              height: 18,
              child: Stack(
                clipBehavior: Clip.none,
                children: <Widget>[
                  Positioned(
                    left: (width / 3) - 24,
                    width: 48,
                    child: Text(
                      '${zoneMin.round()}',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                  Positioned(
                    left: (width * 2 / 3) - 24,
                    width: 48,
                    child: Text(
                      '${zoneMax.round()}',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                        fontFeatures: const <FontFeature>[
                          FontFeature.tabularFigures(),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            );
          },
        ),
        const SizedBox(height: 4),
        SizedBox(
          height: 18,
          child: Row(
            children: <Widget>[
              Expanded(
                child: _SegmentBar(
                  fill: underFill,
                  fillColor: activeBarColor,
                  trackColor: trackBg,
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(999),
                    right: Radius.circular(3),
                  ),
                ),
              ),
              const SizedBox(width: 3),
              Expanded(
                child: _SegmentBar(
                  fill: onTargetFill,
                  fillColor: activeBarColor,
                  trackColor: trackBg,
                  borderRadius: BorderRadius.circular(3),
                ),
              ),
              const SizedBox(width: 3),
              Expanded(
                child: _SegmentBar(
                  fill: overFill,
                  fillColor: activeBarColor,
                  trackColor: trackBg,
                  borderRadius: const BorderRadius.horizontal(
                    left: Radius.circular(3),
                    right: Radius.circular(999),
                  ),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            _ZoneLabel(
              text: 'Under',
              isActive: isUnder,
              activeColor: colorScheme.primary,
            ),
            _ZoneLabel(
              text: 'On target',
              isActive: isOnTarget,
              activeColor: onTargetColor,
            ),
            _ZoneLabel(
              text: 'Over',
              isActive: isOver,
              activeColor: colorScheme.error,
            ),
          ],
        ),
      ],
    );
  }
}

class _SegmentBar extends StatelessWidget {
  const _SegmentBar({
    required this.fill,
    required this.fillColor,
    required this.trackColor,
    required this.borderRadius,
  });

  final double fill;
  final Color fillColor;
  final Color trackColor;
  final BorderRadius borderRadius;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: borderRadius,
      child: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          ColoredBox(color: trackColor),
          if (fill > 0)
            FractionallySizedBox(
              alignment: Alignment.centerLeft,
              widthFactor: fill,
              child: ColoredBox(color: fillColor),
            ),
        ],
      ),
    );
  }
}

class _ZoneLabel extends StatelessWidget {
  const _ZoneLabel({
    required this.text,
    required this.isActive,
    required this.activeColor,
  });

  final String text;
  final bool isActive;
  final Color activeColor;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    return Text(
      text,
      style: theme.textTheme.labelSmall?.copyWith(
        color: isActive ? activeColor : colorScheme.onSurfaceVariant,
        fontWeight: isActive ? FontWeight.w700 : FontWeight.w500,
      ),
    );
  }
}

class _MacroProgressRow extends StatelessWidget {
  const _MacroProgressRow({
    required this.label,
    required this.grams,
    required this.goalGrams,
    required this.amdrProgress,
    required this.zoneStart,
    required this.zoneEnd,
    required this.color,
  });

  final String label;
  final double grams;
  final double goalGrams;
  final double amdrProgress;
  final double zoneStart;
  final double zoneEnd;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;
    final pct = goalGrams > 0 ? ((grams / goalGrams) * 100).round() : 0;
    final effectiveColor = FoodSnapTheme.statusColorForDark(
      color,
      theme.brightness,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          '$label · $pct% · ${grams.round()} of ${goalGrams.round()} g',
          style: theme.textTheme.labelMedium?.copyWith(
            fontWeight: FontWeight.w600,
            fontFeatures: const <FontFeature>[FontFeature.tabularFigures()],
          ),
        ),
        const SizedBox(height: 6),
        SizedBox(
          height: 20,
          width: double.infinity,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(999),
            child: CustomPaint(
              painter: _MacroZoneBarPainter(
                progress: amdrProgress,
                zoneStart: zoneStart,
                zoneEnd: zoneEnd,
                fillColor: effectiveColor,
                trackColor: colorScheme.surfaceContainerHighest,
                outlineColor: colorScheme.onSurfaceVariant.withValues(
                  alpha: 0.7,
                ),
              ),
            ),
          ),
        ),
      ],
    );
  }
}

class _MacroZoneBarPainter extends CustomPainter {
  _MacroZoneBarPainter({
    required this.progress,
    required this.zoneStart,
    required this.zoneEnd,
    required this.fillColor,
    required this.trackColor,
    required this.outlineColor,
  });

  final double progress;
  final double zoneStart;
  final double zoneEnd;
  final Color fillColor;
  final Color trackColor;
  final Color outlineColor;

  @override
  void paint(Canvas canvas, Size size) {
    final trackRRect = RRect.fromRectAndRadius(
      Offset.zero & size,
      Radius.circular(size.height / 2),
    );
    canvas.drawRRect(trackRRect, Paint()..color = trackColor);

    if (progress > 0) {
      final fillWidth = (size.width * progress.clamp(0.0, 1.0));
      final fillRRect = RRect.fromRectAndRadius(
        Rect.fromLTWH(0, 0, fillWidth, size.height),
        Radius.circular(size.height / 2),
      );
      canvas.drawRRect(fillRRect, Paint()..color = fillColor);
    }

    final left = size.width * zoneStart.clamp(0.0, 1.0);
    final right = size.width * zoneEnd.clamp(0.0, 1.0);
    if (right > left) {
      final zoneRect = Rect.fromLTRB(left, 1, right, size.height - 1);
      final zoneRRect = RRect.fromRectAndRadius(
        zoneRect,
        Radius.circular(zoneRect.height / 2),
      );
      canvas.drawRRect(
        zoneRRect,
        Paint()..color = fillColor.withValues(alpha: 0.16),
      );

      final path = Path()..addRRect(zoneRRect);
      final dashPaint = Paint()
        ..color = outlineColor
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.4;
      const dashLen = 4.0;
      const gapLen = 3.0;
      for (final metric in path.computeMetrics()) {
        var distance = 0.0;
        while (distance < metric.length) {
          final next = (distance + dashLen).clamp(0.0, metric.length);
          canvas.drawPath(metric.extractPath(distance, next), dashPaint);
          distance += dashLen + gapLen;
        }
      }
    }
  }

  @override
  bool shouldRepaint(covariant _MacroZoneBarPainter oldDelegate) {
    return oldDelegate.progress != progress ||
        oldDelegate.zoneStart != zoneStart ||
        oldDelegate.zoneEnd != zoneEnd ||
        oldDelegate.fillColor != fillColor ||
        oldDelegate.trackColor != trackColor ||
        oldDelegate.outlineColor != outlineColor;
  }
}
