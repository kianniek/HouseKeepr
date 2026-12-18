import 'package:flutter/material.dart';
import 'package:housekeepr/models/coffee_recipe.dart';

class CoffeeLegend extends StatelessWidget {
  final CoffeeRecipe recipe;
  final int yieldMl;
  const CoffeeLegend({super.key, required this.recipe, required this.yieldMl});

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.onSurface;
    final total = recipe.layers.fold<double>(
      0,
      (sum, layer) => sum + layer.partsRatio,
    );
    return Wrap(
      spacing: 6,
      runSpacing: 3,
      alignment: WrapAlignment.center,
      children: recipe.layers
          .map(
            (layer) => Text(
              '● ${layer.unitLabel} (${(total > 0 && yieldMl > 0) ? (yieldMl * layer.partsRatio / total).round() : 0} ml)',
              style: TextStyle(
                color: color,
                fontSize: 9,
                fontWeight: FontWeight.w600,
              ),
            ),
          )
          .toList(),
    );
  }
}

class CoffeeYieldControl extends StatelessWidget {
  final int value;
  final ValueChanged<int> onChanged;
  const CoffeeYieldControl({
    super.key,
    required this.value,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Row(
      children: [
        Text(
          'Serving yield',
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        const Spacer(),
        IconButton(
          onPressed: () => onChanged(value - 30),
          icon: const Icon(Icons.remove_circle_outline),
        ),
        Text(
          '$value ml',
          style: theme.textTheme.bodyMedium?.copyWith(
            fontWeight: FontWeight.w800,
          ),
        ),
        IconButton(
          onPressed: () => onChanged(value + 30),
          icon: const Icon(Icons.add_circle_outline),
        ),
      ],
    );
  }
}

class CoffeeStepTile extends StatelessWidget {
  final BrewStep step;
  final bool active;
  final int remaining;
  final VoidCallback? onStart;
  const CoffeeStepTile({
    super.key,
    required this.step,
    required this.active,
    required this.remaining,
    required this.onStart,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: CircleAvatar(child: Text('${step.index}')),
        title: Text(
          step.title,
          style: theme.textTheme.titleMedium?.copyWith(
            fontWeight: FontWeight.w700,
          ),
        ),
        subtitle: Text(step.description),
        trailing: onStart == null
            ? null
            : IconButton(
                onPressed: onStart,
                icon: (active && remaining > 0)
                    ? Text('$remaining')
                    : const Icon(Icons.play_arrow_outlined),
              ),
      ),
    );
  }
}
