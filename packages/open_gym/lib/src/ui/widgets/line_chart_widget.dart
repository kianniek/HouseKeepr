import 'package:flutter/material.dart';

/// Material 3 line chart with gradient area fill, optional dashed goal line,
/// X-axis date labels, interactive tap/scrub tooltip, and optional RIR
/// dot-opacity encoding.
class OpenGymLineChart extends StatefulWidget {
  const OpenGymLineChart({
    super.key,
    required this.values,
    this.dates,
    this.rirs,
    this.goalValue,
    this.unit,
    this.height = 140,
  });

  final List<double> values;
  final List<DateTime>? dates;
  final List<int?>? rirs;
  final double? goalValue;
  final String? unit;
  final double height;

  @override
  State<OpenGymLineChart> createState() => _OpenGymLineChartState();
}

class _OpenGymLineChartState extends State<OpenGymLineChart> {
  int? _selectedIndex;

  static const double _leftPad = 36.0;
  static const double _rightPad = 12.0;

  void _selectAt(Offset localPosition, double width) {
    if (widget.values.isEmpty) return;
    final chartW = width - _leftPad - _rightPad;
    if (chartW <= 0) return;

    int nearest = 0;
    if (widget.values.length > 1) {
      final ratio = ((localPosition.dx - _leftPad) / chartW).clamp(0.0, 1.0);
      nearest = (ratio * (widget.values.length - 1)).round();
    }
    if (_selectedIndex != nearest) {
      setState(() => _selectedIndex = nearest);
    }
  }

  String _formatDate(DateTime dt) {
    final local = dt.toLocal();
    return '${local.month}/${local.day}';
  }

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    if (widget.values.isEmpty) {
      return SizedBox(
        height: widget.height,
        child: Center(
          child: Text(
            'No data yet',
            style: textTheme.bodySmall?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final hasDates =
        widget.dates != null && widget.dates!.length == widget.values.length;
    final activeIdx =
        (_selectedIndex != null && _selectedIndex! < widget.values.length)
        ? _selectedIndex
        : null;

    String? tooltipText;
    if (activeIdx != null) {
      final val = widget.values[activeIdx];
      final valStr = val == val.roundToDouble()
          ? val.toStringAsFixed(0)
          : val.toStringAsFixed(1);
      final unitSuffix = widget.unit != null ? ' ${widget.unit}' : '';
      final datePart = hasDates
          ? ' • ${_formatDate(widget.dates![activeIdx])}'
          : '';
      final rirVal = (widget.rirs != null && activeIdx < widget.rirs!.length)
          ? widget.rirs![activeIdx]
          : null;
      final rirPart = rirVal != null ? ' • RIR $rirVal' : '';
      tooltipText = '$valStr$unitSuffix$datePart$rirPart';
    }

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        if (tooltipText != null)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Align(
              alignment: Alignment.centerRight,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: colorScheme.primaryContainer,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  tooltipText,
                  style: textTheme.labelSmall?.copyWith(
                    color: colorScheme.onPrimaryContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ),
          ),
        SizedBox(
          height: widget.height,
          width: double.infinity,
          child: LayoutBuilder(
            builder: (context, constraints) {
              return GestureDetector(
                behavior: HitTestBehavior.opaque,
                onTapDown: (d) =>
                    _selectAt(d.localPosition, constraints.maxWidth),
                onHorizontalDragStart: (d) =>
                    _selectAt(d.localPosition, constraints.maxWidth),
                onHorizontalDragUpdate: (d) =>
                    _selectAt(d.localPosition, constraints.maxWidth),
                onDoubleTap: () => setState(() => _selectedIndex = null),
                child: CustomPaint(
                  painter: _LineChartPainter(
                    values: widget.values,
                    dates: hasDates ? widget.dates : null,
                    rirs: widget.rirs,
                    selectedIndex: activeIdx,
                    goalValue: widget.goalValue,
                    lineColor: colorScheme.primary,
                    goalColor: colorScheme.tertiary,
                    gridColor: colorScheme.outlineVariant,
                    surfaceColor: colorScheme.surface,
                    labelStyle:
                        textTheme.labelSmall?.copyWith(
                          color: colorScheme.onSurfaceVariant,
                        ) ??
                        const TextStyle(fontSize: 10),
                  ),
                ),
              );
            },
          ),
        ),
      ],
    );
  }
}

class _LineChartPainter extends CustomPainter {
  _LineChartPainter({
    required this.values,
    required this.dates,
    required this.rirs,
    required this.selectedIndex,
    required this.goalValue,
    required this.lineColor,
    required this.goalColor,
    required this.gridColor,
    required this.surfaceColor,
    required this.labelStyle,
  });

  final List<double> values;
  final List<DateTime>? dates;
  final List<int?>? rirs;
  final int? selectedIndex;
  final double? goalValue;
  final Color lineColor;
  final Color goalColor;
  final Color gridColor;
  final Color surfaceColor;
  final TextStyle labelStyle;

  @override
  void paint(Canvas canvas, Size size) {
    final allVals = <double>[...values, ?goalValue];
    final minVal = allVals.reduce((a, b) => a < b ? a : b);
    final maxVal = allVals.reduce((a, b) => a > b ? a : b);
    final span = (maxVal - minVal).abs() < 0.01 ? 10.0 : (maxVal - minVal);
    final yMin = minVal - span * 0.15;
    final yMax = maxVal + span * 0.15;

    const leftPad = 36.0;
    const rightPad = 12.0;
    const topPad = 12.0;
    final bottomPad = dates != null ? 22.0 : 12.0;

    final chartW = size.width - leftPad - rightPad;
    final chartH = size.height - topPad - bottomPad;
    if (chartW <= 0 || chartH <= 0) return;

    double yFor(double v) =>
        topPad + chartH * (1 - ((v - yMin) / (yMax - yMin)));

    // Grid line at midpoint
    final gridPaint = Paint()
      ..color = gridColor.withValues(alpha: 0.4)
      ..strokeWidth = 1;
    final midY = topPad + chartH / 2;
    canvas.drawLine(
      Offset(leftPad, midY),
      Offset(size.width - rightPad, midY),
      gridPaint,
    );

    // Dashed goal line
    if (goalValue != null) {
      final gy = yFor(goalValue!);
      final goalPaint = Paint()
        ..color = goalColor
        ..strokeWidth = 1.5;
      const dashW = 6.0;
      const gapW = 4.0;
      double x = leftPad;
      while (x < size.width - rightPad) {
        final endX = (x + dashW).clamp(leftPad, size.width - rightPad);
        canvas.drawLine(Offset(x, gy), Offset(endX, gy), goalPaint);
        x += dashW + gapW;
      }
    }

    // Points
    final points = <Offset>[];
    if (values.length == 1) {
      points.add(Offset(leftPad + chartW * 0.65, yFor(values.first)));
    } else {
      for (var i = 0; i < values.length; i++) {
        final px = leftPad + (chartW * i / (values.length - 1));
        points.add(Offset(px, yFor(values[i])));
      }
    }

    // Area fill
    final fillPath = Path();
    if (points.length == 1) {
      final p = points.first;
      fillPath.moveTo(leftPad, topPad + chartH);
      fillPath.lineTo(p.dx, p.dy);
      fillPath.lineTo(p.dx, topPad + chartH);
      fillPath.close();
    } else {
      fillPath.moveTo(points.first.dx, topPad + chartH);
      for (final p in points) {
        fillPath.lineTo(p.dx, p.dy);
      }
      fillPath.lineTo(points.last.dx, topPad + chartH);
      fillPath.close();
    }
    final fillPaint = Paint()
      ..shader = LinearGradient(
        begin: Alignment.topCenter,
        end: Alignment.bottomCenter,
        colors: <Color>[
          lineColor.withValues(alpha: 0.28),
          lineColor.withValues(alpha: 0.02),
        ],
      ).createShader(Rect.fromLTWH(leftPad, topPad, chartW, chartH));
    canvas.drawPath(fillPath, fillPaint);

    // Line
    if (points.length > 1) {
      final linePath = Path()..moveTo(points.first.dx, points.first.dy);
      for (var i = 1; i < points.length; i++) {
        linePath.lineTo(points[i].dx, points[i].dy);
      }
      canvas.drawPath(
        linePath,
        Paint()
          ..color = lineColor
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2.5,
      );
    }

    // Scrub vertical hairline
    if (selectedIndex != null && selectedIndex! < points.length) {
      final sp = points[selectedIndex!];
      canvas.drawLine(
        Offset(sp.dx, topPad),
        Offset(sp.dx, topPad + chartH),
        Paint()
          ..color = lineColor.withValues(alpha: 0.45)
          ..strokeWidth = 1.2,
      );
    }

    // Dots (with optional RIR dot-opacity encoding)
    for (var i = 0; i < points.length; i++) {
      final p = points[i];
      final rir = (rirs != null && i < rirs!.length) ? rirs![i] : null;
      final alpha = rir == null
          ? 1.0
          : (1.0 - rir.clamp(0, 4) * 0.17).clamp(0.32, 1.0);
      if (selectedIndex == i) {
        canvas.drawCircle(p, 7, Paint()..color = lineColor.withValues(alpha: 0.25));
        canvas.drawCircle(p, 5, Paint()..color = surfaceColor);
        canvas.drawCircle(
          p,
          4,
          Paint()..color = lineColor.withValues(alpha: alpha),
        );
      } else {
        canvas.drawCircle(
          p,
          4,
          Paint()..color = lineColor.withValues(alpha: alpha),
        );
        if (rir != null && alpha < 0.9) {
          canvas.drawCircle(
            p,
            4,
            Paint()
              ..color = lineColor
              ..style = PaintingStyle.stroke
              ..strokeWidth = 1,
          );
        }
      }
    }

    // Y labels
    final tpMax = TextPainter(
      text: TextSpan(text: maxVal.toStringAsFixed(0), style: labelStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    tpMax.paint(canvas, Offset(2, topPad));

    final tpMin = TextPainter(
      text: TextSpan(text: minVal.toStringAsFixed(0), style: labelStyle),
      textDirection: TextDirection.ltr,
    )..layout();
    tpMin.paint(canvas, Offset(2, topPad + chartH - tpMin.height));

    // X-axis date labels (start, mid, end)
    if (dates != null && dates!.isNotEmpty) {
      final indices = <int>{
        0,
        if (dates!.length > 2) dates!.length ~/ 2,
        dates!.length - 1,
      }.toList()..sort();
      for (final idx in indices) {
        final dt = dates![idx].toLocal();
        final label = '${dt.month}/${dt.day}';
        final tp = TextPainter(
          text: TextSpan(text: label, style: labelStyle),
          textDirection: TextDirection.ltr,
        )..layout();
        final px = points[idx].dx;
        final dx = (px - tp.width / 2).clamp(
          leftPad,
          size.width - rightPad - tp.width,
        );
        tp.paint(canvas, Offset(dx, topPad + chartH + 4));
      }
    }
  }

  @override
  bool shouldRepaint(covariant _LineChartPainter oldDelegate) =>
      oldDelegate.values != values ||
      oldDelegate.dates != dates ||
      oldDelegate.rirs != rirs ||
      oldDelegate.selectedIndex != selectedIndex ||
      oldDelegate.goalValue != goalValue ||
      oldDelegate.lineColor != lineColor ||
      oldDelegate.goalColor != goalColor ||
      oldDelegate.gridColor != gridColor ||
      oldDelegate.surfaceColor != surfaceColor ||
      oldDelegate.labelStyle != labelStyle;
}
