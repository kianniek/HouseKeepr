import 'package:flutter/material.dart';
import 'package:housekeepr/models/coffee_recipe.dart';

class CoffeeLegend extends StatelessWidget {
  final CoffeeRecipe recipe;
  final int yieldMl;
  const CoffeeLegend({super.key, required this.recipe, required this.yieldMl});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final total = recipe.layers.fold<double>(
      0,
      (sum, layer) => sum + layer.partsRatio,
    );
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: recipe.layers.map((layer) {
        final ml = (total > 0 && yieldMl > 0)
            ? (yieldMl * layer.partsRatio / total).round()
            : 0;
        return Container(
          margin: const EdgeInsets.only(bottom: 8),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
          decoration: BoxDecoration(
            color: scheme.surfaceContainerLow,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: scheme.outlineVariant),
          ),
          child: Row(
            children: [
              Container(
                width: 10,
                height: 10,
                decoration: BoxDecoration(
                  color: Color(layer.color),
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: scheme.outlineVariant.withValues(alpha: 0.7),
                    width: 0.8,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  layer.unitLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: scheme.onSurface,
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 6),
              Text(
                '$ml ml',
                style: TextStyle(
                  color: scheme.onSurfaceVariant,
                  fontSize: 12,
                  fontWeight: FontWeight.w500,
                  fontFamily: 'monospace',
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        );
      }).toList(),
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
    final scheme = theme.colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Row(
        children: [
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Serving yield',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'Scales cup ratios automatically',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          _CircleStepButton(
            icon: Icons.remove,
            tooltip: 'Decrease serving yield',
            onPressed: () => onChanged(value - 30),
          ),
          SizedBox(
            width: 68,
            child: Text(
              '$value ml',
              textAlign: TextAlign.center,
              style: theme.textTheme.titleMedium?.copyWith(
                color: scheme.primary,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          _CircleStepButton(
            icon: Icons.add,
            tooltip: 'Increase serving yield',
            onPressed: () => onChanged(value + 30),
          ),
        ],
      ),
    );
  }
}

class _CircleStepButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;

  const _CircleStepButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      shape: CircleBorder(side: BorderSide(color: scheme.outlineVariant)),
      child: InkWell(
        onTap: onPressed,
        customBorder: const CircleBorder(),
        child: Tooltip(
          message: tooltip,
          child: SizedBox(
            width: 36,
            height: 36,
            child: Icon(icon, size: 18, color: scheme.onSurface),
          ),
        ),
      ),
    );
  }
}

class CoffeeStepTile extends StatelessWidget {
  final BrewStep step;
  final bool active;
  final bool completed;
  final int remaining;
  final VoidCallback? onStart;
  final VoidCallback? onToggleComplete;

  const CoffeeStepTile({
    super.key,
    required this.step,
    required this.active,
    this.completed = false,
    required this.remaining,
    required this.onStart,
    this.onToggleComplete,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final hasTimer = step.durationSeconds != null && step.durationSeconds! > 0;
    final timerSeconds = active && remaining > 0
        ? remaining
        : (step.durationSeconds ?? 0);
    final timerDone = active && remaining == 0 && hasTimer;

    return Container(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: active ? scheme.primary : scheme.outlineVariant,
          width: active ? 1.4 : 1.0,
        ),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Container(
            width: 32,
            height: 32,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: completed || timerDone
                  ? scheme.primaryContainer
                  : scheme.secondaryContainer,
              shape: BoxShape.circle,
            ),
            child: Text(
              '${step.index}',
              style: theme.textTheme.titleSmall?.copyWith(
                color: completed || timerDone
                    ? scheme.onPrimaryContainer
                    : scheme.onSecondaryContainer,
                fontWeight: FontWeight.w700,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  step.title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                    decoration: completed ? TextDecoration.lineThrough : null,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  step.description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    height: 1.35,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 10),
          if (hasTimer)
            Material(
              color: active && remaining > 0
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHigh,
              borderRadius: BorderRadius.circular(999),
              child: InkWell(
                onTap: onStart,
                borderRadius: BorderRadius.circular(999),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 7,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        timerDone
                            ? Icons.check
                            : active && remaining > 0
                            ? Icons.pause
                            : Icons.play_arrow,
                        size: 16,
                        color: active && remaining > 0
                            ? scheme.onPrimaryContainer
                            : scheme.primary,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        timerDone ? 'Done' : '${timerSeconds}s',
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: active && remaining > 0
                              ? scheme.onPrimaryContainer
                              : scheme.primary,
                          fontFeatures: const [FontFeature.tabularFigures()],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            )
          else
            Material(
              color: completed
                  ? scheme.primaryContainer
                  : scheme.surfaceContainerHigh,
              shape: const CircleBorder(),
              child: InkWell(
                onTap: onToggleComplete,
                customBorder: const CircleBorder(),
                child: SizedBox(
                  width: 36,
                  height: 36,
                  child: Icon(
                    completed ? Icons.done_all : Icons.check,
                    size: 18,
                    color: completed
                        ? scheme.onPrimaryContainer
                        : scheme.onSurfaceVariant,
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}
