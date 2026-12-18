import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../ai/nutrition_estimator.dart';
import '../models/meal_log.dart';

/// Single plain-text note row inside [FoodNoteCard] with an inline status/kcal pill.
class FoodNoteLineRow extends StatelessWidget {
  const FoodNoteLineRow({
    super.key,
    required this.controller,
    required this.focusNode,
    this.hintText,
    required this.isEstimating,
    required this.isUnrecognized,
    this.linkedLog,
    this.lastEstimate,
    required this.canRemoveOnBackspace,
    required this.onChanged,
    required this.onSubmitted,
    required this.onBackspaceEmpty,
    this.onTapPill,
    this.onTapAdd,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final String? hintText;
  final bool isEstimating;
  final bool isUnrecognized;
  final MealLog? linkedLog;
  final NutritionEstimate? lastEstimate;
  final bool canRemoveOnBackspace;
  final ValueChanged<String> onChanged;
  final ValueChanged<String> onSubmitted;
  final VoidCallback onBackspaceEmpty;
  final VoidCallback? onTapPill;
  final VoidCallback? onTapAdd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: <Widget>[
        Expanded(
          child: Focus(
            skipTraversal: true,
            onKeyEvent: (_, event) {
              if (event is KeyDownEvent &&
                  event.logicalKey == LogicalKeyboardKey.backspace &&
                  canRemoveOnBackspace &&
                  controller.text.isEmpty) {
                onBackspaceEmpty();
                return KeyEventResult.handled;
              }
              return KeyEventResult.ignored;
            },
            child: TextField(
              controller: controller,
              focusNode: focusNode,
              maxLines: 1,
              textInputAction: TextInputAction.next,
              textCapitalization: TextCapitalization.sentences,
              style: theme.textTheme.bodyMedium,
              decoration: InputDecoration(
                isDense: true,
                border: InputBorder.none,
                hintText: hintText,
                hintStyle: theme.textTheme.bodyMedium?.copyWith(
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.7),
                ),
                contentPadding: const EdgeInsets.symmetric(vertical: 8),
              ),
              onChanged: onChanged,
              onSubmitted: onSubmitted,
            ),
          ),
        ),
        const SizedBox(width: 8),
        _buildTrailingStatus(theme, colorScheme),
      ],
    );
  }

  Widget _buildTrailingStatus(ThemeData theme, ColorScheme colorScheme) {
    if (isEstimating) {
      return const Padding(
        padding: EdgeInsets.symmetric(horizontal: 8, vertical: 4),
        child: SizedBox(
          width: 14,
          height: 14,
          child: CircularProgressIndicator(strokeWidth: 2),
        ),
      );
    }

    if (isUnrecognized) {
      return Material(
        color: colorScheme.errorContainer,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTapPill,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
            child: Text(
              '?',
              style: theme.textTheme.labelMedium?.copyWith(
                color: colorScheme.onErrorContainer,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ),
      );
    }

    final log = linkedLog;
    if (log != null) {
      final isAi =
          lastEstimate?.source == NutritionEstimateSource.onDeviceLlm ||
          log.estimationSource == NutritionEstimateSource.onDeviceLlm.name;
      final bgColor = isAi
          ? colorScheme.primaryContainer
          : colorScheme.secondaryContainer;
      final fgColor = isAi
          ? colorScheme.onPrimaryContainer
          : colorScheme.onSecondaryContainer;
      final kcalText = '~${log.kcal.round()} kcal';
      final proteinSuffix = log.proteinGrams >= 1
          ? ' · ${log.proteinGrams.round()}g P'
          : '';

      return Material(
        color: bgColor,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onTapPill,
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Icon(
                  isAi ? Icons.auto_awesome_rounded : Icons.menu_book_rounded,
                  size: 13,
                  color: fgColor,
                ),
                const SizedBox(width: 4),
                Text(
                  '$kcalText$proteinSuffix',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: fgColor,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ],
            ),
          ),
        ),
      );
    }

    return IconButton(
      tooltip: 'Estimate meal',
      visualDensity: VisualDensity.compact,
      iconSize: 18,
      padding: EdgeInsets.zero,
      constraints: const BoxConstraints(minWidth: 28, minHeight: 28),
      color: colorScheme.onSurfaceVariant,
      icon: const Icon(Icons.add_rounded),
      onPressed: onTapAdd,
    );
  }
}
