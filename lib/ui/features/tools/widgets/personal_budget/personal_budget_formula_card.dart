import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../cubits/personal_budget_cubit.dart';

class PersonalBudgetFormulaCard extends StatelessWidget {
  final TextEditingController formulaController;
  final String formulaError;
  final VoidCallback onResetFormula;

  const PersonalBudgetFormulaCard({
    super.key,
    required this.formulaController,
    required this.formulaError,
    required this.onResetFormula,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              'Contribution Formula',
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
              ),
              textAlign: TextAlign.center,
            ),
            const SizedBox(height: 16),
            GestureDetector(
              behavior: HitTestBehavior.translucent,
              onDoubleTap: onResetFormula,
              child: TextField(
                controller: formulaController,
                decoration: InputDecoration(
                  labelText: 'Formula',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                  errorText: formulaError.isNotEmpty ? formulaError : null,
                  filled: true,
                  fillColor: scheme.surface,
                ),
                onChanged: (val) {
                  context.read<PersonalBudgetCubit>().updateFormula(val);
                },
              ),
            ),
            const SizedBox(height: 16),
            Text(
              'AVAILABLE VARIABLES',
              style: theme.textTheme.bodySmall?.copyWith(
                fontWeight: FontWeight.bold,
                letterSpacing: 1.2,
                color: scheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 8),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.06),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Table(
                columnWidths: const {
                  0: IntrinsicColumnWidth(),
                  1: FlexColumnWidth(),
                },
                children: [
                  _variableRow(
                    theme,
                    scheme,
                    'salary',
                    'Gross salary — use DiscretionaryIncome (salary - fixedCosts) when you mean after fixed costs',
                    bottomPadding: 8.0,
                  ),
                  _variableRow(
                    theme,
                    scheme,
                    'fixedCosts',
                    'Your fixed monthly costs',
                    bottomPadding: 8.0,
                  ),
                  _variableRow(
                    theme,
                    scheme,
                    'DiscretionaryIncome',
                    'salary - fixedCosts (use DiscretionaryIncome in formulas for after-fixed-cost salary)',
                  ),
                  _variableRow(
                    theme,
                    scheme,
                    'householdExpenses',
                    'Total household expenses to ',
                    topPadding: 8.0,
                  ),
                  _variableRow(
                    theme,
                    scheme,
                    'householdMembers',
                    'Number of household members (divisor)',
                    topPadding: 8.0,
                  ),
                  _variableRow(
                    theme,
                    scheme,
                    'household',
                    'householdExpenses / householdMembers',
                    topPadding: 8.0,
                  ),
                  _variableRow(
                    theme,
                    scheme,
                    'Surplus',
                    'max(0, DiscretionaryIncome - household)',
                    topPadding: 8.0,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  TableRow _variableRow(
    ThemeData theme,
    ColorScheme scheme,
    String name,
    String description, {
    double topPadding = 0.0,
    double bottomPadding = 0.0,
  }) {
    return TableRow(
      children: [
        Padding(
          padding: EdgeInsets.only(
            right: 12.0,
            top: topPadding,
            bottom: bottomPadding,
          ),
          child: Text(
            name,
            style: TextStyle(
              fontFamily: 'monospace',
              fontWeight: FontWeight.bold,
              color: scheme.primary,
            ),
          ),
        ),
        Text(
          description,
          style: TextStyle(
            fontSize: 13,
            color: theme.textTheme.bodyMedium?.color,
          ),
        ),
      ],
    );
  }
}
