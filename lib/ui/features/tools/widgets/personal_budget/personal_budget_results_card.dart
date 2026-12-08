import 'package:flutter/material.dart';
import 'package:housekeepr/core/extensions.dart';

class PersonalBudgetResultsCard extends StatelessWidget {
  final double contribution;
  final double leftover;
  final ValueChanged<String> onCopy;

  const PersonalBudgetResultsCard({
    super.key,
    required this.contribution,
    required this.leftover,
    required this.onCopy,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        InkWell(
          onTap: () => onCopy(contribution.toTrimmedFixed(2)),
          borderRadius: BorderRadius.circular(12),
          child: Card(
            elevation: 4,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(color: scheme.primaryContainer, width: 2),
            ),
            child: Padding(
              padding: const EdgeInsets.all(24.0),
              child: Column(
                children: [
                  Text(
                    'Contribution Amount (1x)',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    contribution.toCurrency(
                      symbol: '€',
                      fractionDigits: 2,
                      trimTrailingZeros: true,
                    ),
                    style: TextStyle(
                      fontSize: 36,
                      fontWeight: FontWeight.bold,
                      color: scheme.primary,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.content_copy,
                        size: 14,
                        color: scheme.onSurfaceVariant,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Tap to copy',
                        style: TextStyle(
                          fontSize: 13,
                          color: scheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
        const SizedBox(height: 16),
        InkWell(
          onTap: () => onCopy(leftover.toTrimmedFixed(2)),
          borderRadius: BorderRadius.circular(12),
          child: Card(
            elevation: 2,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
              side: BorderSide(
                color: leftover >= 0
                    ? scheme.tertiaryContainer
                    : scheme.errorContainer,
                width: 1.5,
              ),
            ),
            color: leftover >= 0
                ? scheme.tertiaryContainer
                : scheme.errorContainer,
            child: Padding(
              padding: const EdgeInsets.all(20.0),
              child: Column(
                children: [
                  Text(
                    'Leftover (After fixed costs & contribution)',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w500,
                      color: leftover >= 0
                          ? scheme.onTertiaryContainer
                          : scheme.onErrorContainer,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    leftover.toCurrency(
                      symbol: '€',
                      fractionDigits: 2,
                      trimTrailingZeros: true,
                    ),
                    style: theme.textTheme.headlineMedium?.copyWith(
                      fontWeight: FontWeight.bold,
                      color: leftover >= 0
                          ? scheme.onTertiaryContainer
                          : scheme.onErrorContainer,
                    ),
                  ),
                  const SizedBox(height: 4),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(
                        Icons.content_copy,
                        size: 14,
                        color: leftover >= 0
                            ? scheme.onTertiaryContainer
                            : scheme.onErrorContainer,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        'Tap to copy',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: leftover >= 0
                              ? scheme.onTertiaryContainer
                              : scheme.onErrorContainer,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ],
    );
  }
}
