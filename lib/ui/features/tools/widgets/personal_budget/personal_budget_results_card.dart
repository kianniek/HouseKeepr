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
    final positive = leftover >= 0;

    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: _OutcomeTile(
              label: 'Contribution (1x)',
              value: contribution.toCurrency(
                symbol: kCurrencySymbol,
                fractionDigits: 2,
                trimTrailingZeros: false,
              ),
              caption: 'Tap to copy',
              backgroundColor: scheme.surfaceContainer,
              borderColor: scheme.outlineVariant,
              labelColor: scheme.onSurfaceVariant,
              valueColor: scheme.primary,
              captionColor: scheme.onSurfaceVariant,
              onTap: () => onCopy(contribution.toTrimmedFixed(2)),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _OutcomeTile(
              label: 'Monthly Leftover',
              value: leftover.toCurrency(
                symbol: kCurrencySymbol,
                fractionDigits: 2,
                trimTrailingZeros: false,
              ),
              caption: 'After fixed & share',
              backgroundColor: positive
                  ? scheme.secondaryContainer
                  : scheme.errorContainer,
              borderColor: positive
                  ? scheme.outlineVariant
                  : scheme.error.withValues(alpha: 0.4),
              labelColor: positive
                  ? scheme.onSecondaryContainer
                  : scheme.onErrorContainer,
              valueColor: positive
                  ? scheme.onSecondaryContainer
                  : scheme.onErrorContainer,
              captionColor: positive
                  ? scheme.onSecondaryContainer.withValues(alpha: 0.85)
                  : scheme.onErrorContainer.withValues(alpha: 0.85),
              onTap: () => onCopy(leftover.toTrimmedFixed(2)),
            ),
          ),
        ],
      ),
    );
  }
}

class _OutcomeTile extends StatelessWidget {
  final String label;
  final String value;
  final String caption;
  final Color backgroundColor;
  final Color borderColor;
  final Color labelColor;
  final Color valueColor;
  final Color captionColor;
  final VoidCallback onTap;

  const _OutcomeTile({
    required this.label,
    required this.value,
    required this.caption,
    required this.backgroundColor,
    required this.borderColor,
    required this.labelColor,
    required this.valueColor,
    required this.captionColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Material(
      color: backgroundColor,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(20),
        side: BorderSide(color: borderColor),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(20),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    label,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: labelColor,
                      fontWeight: FontWeight.w500,
                    ),
                  ),
                  const SizedBox(height: 6),
                  FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: Alignment.centerLeft,
                    child: Text(
                      value,
                      style: theme.textTheme.headlineMedium?.copyWith(
                        color: valueColor,
                        fontWeight: FontWeight.w700,
                        fontFeatures: const [FontFeature.tabularFigures()],
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Icon(Icons.content_copy, size: 13, color: captionColor),
                  const SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      caption,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: captionColor,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
