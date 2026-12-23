import 'package:flutter/material.dart';
import 'package:housekeepr/models/coffee_recipe.dart';

class CoffeeCupWidget extends StatelessWidget {
  final CoffeeRecipe recipe;
  final int yieldMl;
  const CoffeeCupWidget({
    super.key,
    required this.recipe,
    required this.yieldMl,
  });

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _CupPainter(
        recipe,
        yieldMl,
        Theme.of(context).colorScheme.onSurface,
      ),
    );
  }
}

class _CupPainter extends CustomPainter {
  final CoffeeRecipe recipe;
  final int yieldMl;
  final Color outlineColor;
  const _CupPainter(this.recipe, this.yieldMl, this.outlineColor);

  @override
  void paint(Canvas canvas, Size size) {
    final scaleX = size.width / 110;
    final scaleY = size.height / 110;
    canvas.save();
    canvas.scale(scaleX, scaleY);

    final cupRect = RRect.fromRectAndRadius(
      const Rect.fromLTWH(20, 20, 56, 72),
      const Radius.circular(8),
    );

    final outline = Paint()
      ..color = outlineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 5
      ..strokeCap = StrokeCap.round
      ..strokeJoin = StrokeJoin.round;

    // Handle drawn behind the cup body.
    final handlePath = Path()
      ..moveTo(76, 34)
      ..cubicTo(94, 34, 94, 68, 76, 68);
    canvas.drawPath(handlePath, outline);

    // Layered beverage interior clipped to rounded cup.
    canvas.save();
    canvas.clipRRect(cupRect);
    final total = recipe.layers.fold<double>(
      0,
      (sum, layer) => sum + layer.partsRatio,
    );
    var bottom = 92.0;
    if (total > 0 && yieldMl > 0) {
      for (final layer in recipe.layers) {
        final height = 72.0 * (layer.partsRatio / total);
        final top = (bottom - height).clamp(20.0, 92.0);
        canvas.drawRect(
          Rect.fromLTRB(20, top, 76, bottom),
          Paint()..color = Color(layer.color),
        );
        bottom = top;
      }
    }
    canvas.restore();

    // Cup outline.
    canvas.drawRRect(cupRect, outline);
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _CupPainter oldDelegate) {
    if (oldDelegate.recipe.id != recipe.id ||
        oldDelegate.yieldMl != yieldMl ||
        oldDelegate.outlineColor != outlineColor ||
        oldDelegate.recipe.layers.length != recipe.layers.length) {
      return true;
    }
    for (var i = 0; i < recipe.layers.length; i++) {
      final a = oldDelegate.recipe.layers[i];
      final b = recipe.layers[i];
      if (a.color != b.color ||
          a.partsRatio != b.partsRatio ||
          a.unitLabel != b.unitLabel) {
        return true;
      }
    }
    return false;
  }
}
