import 'dart:math';

import 'package:flutter/material.dart';
import 'package:housekeepr/models/coffee_recipe.dart';

import 'coffee_cup_widget.dart';
import 'coffee_recipe_details.dart';

class CoffeePickerCard extends StatefulWidget {
  final CoffeeRecipe recipe;
  final int yieldMl;
  final bool spinning;
  final Duration spinDuration;
  final VoidCallback onSpin;
  final bool showResult;

  const CoffeePickerCard({
    super.key,
    required this.recipe,
    required this.yieldMl,
    required this.spinning,
    required this.spinDuration,
    required this.onSpin,
    required this.showResult,
  });

  @override
  State<CoffeePickerCard> createState() => _CoffeePickerCardState();
}

class _CoffeePickerCardState extends State<CoffeePickerCard>
    with SingleTickerProviderStateMixin {
  late final AnimationController _rotationController;
  late bool _showResult;

  @override
  void initState() {
    super.initState();
    _showResult = widget.showResult;
    _rotationController = AnimationController(
      vsync: this,
      duration: widget.spinDuration,
    );
    if (widget.spinning) _rotationController.forward();
  }

  @override
  void didUpdateWidget(covariant CoffeePickerCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.spinning && !oldWidget.spinning) {
      _showResult = false;
      _rotationController
        ..reset()
        ..repeat();
    } else if (!widget.spinning && oldWidget.spinning) {
      _rotationController.stop();
      _showResult = true;
    }
  }

  @override
  void dispose() {
    _rotationController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      height: 250,
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerHighest,
        borderRadius: BorderRadius.circular(24),
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        transitionBuilder: (child, animation) =>
            FadeTransition(opacity: animation, child: child),
        child: widget.spinning
            ? Center(
                key: const ValueKey('spinning'),
                child: AnimatedBuilder(
                  animation: _rotationController,
                  builder: (context, child) => Transform.rotate(
                    angle: _rotationController.value * 2 * pi,
                    child: child,
                  ),
                  child: CustomPaint(
                    size: const Size.square(96),
                    painter: _WheelPainter(scheme),
                  ),
                ),
              )
            : _showResult
            ? Center(
                key: ValueKey('result-${widget.recipe.id}'),
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    Text(
                      widget.recipe.displayName,
                      style: TextStyle(
                        color: scheme.onSurface,
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    const SizedBox(height: 14),
                    SizedBox(
                      height: 92,
                      width: 110,
                      child: CoffeeCupWidget(
                        recipe: widget.recipe,
                        yieldMl: widget.yieldMl,
                      ),
                    ),
                    const SizedBox(height: 14),
                    CoffeeLegend(
                      recipe: widget.recipe,
                      yieldMl: widget.yieldMl,
                    ),
                  ],
                ),
              )
            : Center(
                key: const ValueKey('wheel'),
                child: CoffeeWheel(onSpin: widget.onSpin),
              ),
      ),
    );
  }
}

class CoffeeWheel extends StatelessWidget {
  final VoidCallback onSpin;
  const CoffeeWheel({super.key, required this.onSpin});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Column(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Text(
          'What to brew?',
          style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 13),
        ),
        Text('▼', style: TextStyle(color: scheme.onSurface, fontSize: 12)),
        const SizedBox(height: 2),
        GestureDetector(
          onTap: onSpin,
          child: SizedBox(
            width: 96,
            height: 96,
            child: CustomPaint(painter: _WheelPainter(scheme)),
          ),
        ),
        const SizedBox(height: 12),
        FilledButton(
          onPressed: onSpin,
          style: FilledButton.styleFrom(
            backgroundColor: scheme.primary,
            foregroundColor: scheme.onPrimary,
          ),
          child: const Text(
            'TAP TO SPIN',
            style: TextStyle(fontWeight: FontWeight.w800),
          ),
        ),
      ],
    );
  }
}

class _WheelPainter extends CustomPainter {
  final ColorScheme scheme;
  const _WheelPainter(this.scheme);

  @override
  void paint(Canvas canvas, Size size) {
    final center = size.center(Offset.zero);
    final radius = size.shortestSide / 2;
    final colors = [
      scheme.primary,
      scheme.secondary,
      scheme.tertiary,
      scheme.primaryContainer,
      scheme.secondaryContainer,
      scheme.surfaceContainerLow,
    ];
    for (var index = 0; index < colors.length; index++) {
      canvas.drawArc(
        Rect.fromCircle(center: center, radius: radius),
        -pi / 2 + index * pi / 3,
        pi / 3,
        true,
        Paint()..color = colors[index],
      );
    }
    canvas.drawCircle(
      center,
      radius * .35,
      Paint()..color = scheme.surfaceContainerHighest,
    );
    canvas.drawCircle(center, radius * .12, Paint()..color = scheme.onSurface);
  }

  @override
  bool shouldRepaint(covariant _WheelPainter oldDelegate) =>
      oldDelegate.scheme != scheme;
}
