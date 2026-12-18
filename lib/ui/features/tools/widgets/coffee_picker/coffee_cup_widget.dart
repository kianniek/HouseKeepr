import 'dart:math';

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
    final cup = Rect.fromLTWH(8, 4, size.width * .65, size.height - 8);
    final total = recipe.layers.fold<double>(
      0,
      (sum, layer) => sum + layer.partsRatio,
    );
    var top = cup.bottom;
    if (total > 0 && yieldMl > 0) {
      for (final layer in recipe.layers) {
        final layerYield = yieldMl * layer.partsRatio / total;
        final height = cup.height * layerYield / yieldMl;
        canvas.drawRect(
          Rect.fromLTRB(cup.left, top - height, cup.right, top),
          Paint()..color = Color(layer.color),
        );
        top -= height;
      }
    }
    final outline = Paint()
      ..color = outlineColor
      ..style = PaintingStyle.stroke
      ..strokeWidth = 8;
    canvas.drawRRect(
      RRect.fromRectAndRadius(cup, const Radius.circular(5)),
      outline,
    );
    canvas.drawArc(
      Rect.fromLTWH(
        cup.right - 2,
        size.height * .3,
        size.width * .3,
        size.height * .35,
      ),
      -pi / 2,
      pi,
      false,
      outline,
    );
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
