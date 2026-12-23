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
  final VoidCallback? onEdit;
  final bool showResult;

  const CoffeePickerCard({
    super.key,
    required this.recipe,
    required this.yieldMl,
    required this.spinning,
    required this.spinDuration,
    required this.onSpin,
    this.onEdit,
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
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: AnimatedSwitcher(
        duration: const Duration(milliseconds: 280),
        transitionBuilder: (child, animation) =>
            FadeTransition(opacity: animation, child: child),
        child: widget.spinning
            ? SizedBox(
                key: const ValueKey('spinning'),
                height: 196,
                child: Center(
                  child: AnimatedBuilder(
                    animation: _rotationController,
                    builder: (context, child) => Transform.rotate(
                      angle: _rotationController.value * 2 * pi,
                      child: child,
                    ),
                    child: CustomPaint(
                      size: const Size.square(104),
                      painter: _WheelPainter(scheme),
                    ),
                  ),
                ),
              )
            : _showResult
            ? Column(
                key: ValueKey('result-${widget.recipe.id}'),
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              widget.recipe.displayName,
                              style: theme.textTheme.headlineMedium?.copyWith(
                                color: scheme.onSurface,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            const SizedBox(height: 4),
                            Text(
                              widget.recipe.description,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: scheme.onSurfaceVariant,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                      if (widget.onEdit != null) ...[
                        const SizedBox(width: 10),
                        Material(
                          color: scheme.surfaceContainerHigh,
                          shape: const CircleBorder(),
                          child: InkWell(
                            onTap: widget.onEdit,
                            customBorder: const CircleBorder(),
                            child: Tooltip(
                              message: 'Edit recipe',
                              child: SizedBox(
                                width: 40,
                                height: 40,
                                child: Icon(
                                  Icons.edit_outlined,
                                  size: 18,
                                  color: scheme.onSurface,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    crossAxisAlignment: CrossAxisAlignment.center,
                    children: [
                      Expanded(
                        flex: 5,
                        child: Container(
                          height: 128,
                          alignment: Alignment.center,
                          padding: const EdgeInsets.all(14),
                          decoration: BoxDecoration(
                            color: scheme.surfaceContainerLow,
                            borderRadius: BorderRadius.circular(16),
                            border: Border.all(color: scheme.outlineVariant),
                          ),
                          child: SizedBox(
                            width: 96,
                            height: 96,
                            child: CoffeeCupWidget(
                              recipe: widget.recipe,
                              yieldMl: widget.yieldMl,
                            ),
                          ),
                        ),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        flex: 7,
                        child: CoffeeLegend(
                          recipe: widget.recipe,
                          yieldMl: widget.yieldMl,
                        ),
                      ),
                    ],
                  ),
                ],
              )
            : SizedBox(
                key: const ValueKey('wheel'),
                height: 204,
                child: Center(child: CoffeeWheel(onSpin: widget.onSpin)),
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
        const SizedBox(height: 4),
        GestureDetector(
          onTap: onSpin,
          child: SizedBox(
            width: 96,
            height: 96,
            child: CustomPaint(painter: _WheelPainter(scheme)),
          ),
        ),
        const SizedBox(height: 14),
        FilledButton(
          onPressed: onSpin,
          style: FilledButton.styleFrom(
            backgroundColor: scheme.primary,
            foregroundColor: scheme.onPrimary,
            shape: const StadiumBorder(),
          ),
          child: const Text(
            'TAP TO SPIN',
            style: TextStyle(fontWeight: FontWeight.w700),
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
        -1.5707963267948966 + index * 1.0471975511965976,
        1.0471975511965976,
        true,
        Paint()..color = colors[index],
      );
    }
    canvas.drawCircle(
      center,
      radius * .35,
      Paint()..color = scheme.surfaceContainer,
    );
    canvas.drawCircle(center, radius * .12, Paint()..color = scheme.onSurface);
  }

  @override
  bool shouldRepaint(covariant _WheelPainter oldDelegate) =>
      oldDelegate.scheme != scheme;
}
