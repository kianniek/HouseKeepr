import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:housekeepr/core/extensions.dart';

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

  void _insertVariable(BuildContext context, String variableName) {
    final selection = formulaController.selection;
    final text = formulaController.text;
    final start = selection.isValid ? selection.start : text.length;
    final end = selection.isValid ? selection.end : text.length;
    final nextText = text.replaceRange(start, end, variableName);
    formulaController.value = TextEditingValue(
      text: nextText,
      selection: TextSelection.collapsed(offset: start + variableName.length),
    );
    context.read<PersonalBudgetCubit>().updateFormula(nextText);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final state = context.watch<PersonalBudgetCubit>().state;

    final discretionary = state.salary - state.fixedCosts;
    final members = state.householdMembers > 0 ? state.householdMembers : 1;
    final household = state.householdExpenses / members;
    final surplus = discretionary - household > 0
        ? discretionary - household
        : 0.0;

    final isValid = formulaError.isEmpty;

    String fmtEuro(double value) => value.toCurrency(
      symbol: kCurrencySymbol,
      fractionDigits: 2,
      trimTrailingZeros: true,
    );

    final variables = <_FormulaVarSpec>[
      _FormulaVarSpec(
        name: 'salary',
        value: fmtEuro(state.salary),
        description:
            'Gross salary. Use DiscretionaryIncome when you mean after fixed costs.',
      ),
      _FormulaVarSpec(
        name: 'fixedCosts',
        value: fmtEuro(state.fixedCosts),
        description: 'Your personal fixed monthly costs.',
      ),
      _FormulaVarSpec(
        name: 'DiscretionaryIncome',
        value: fmtEuro(discretionary),
        description: 'salary − fixedCosts (after-fixed-cost salary).',
      ),
      _FormulaVarSpec(
        name: 'householdExpenses',
        value: fmtEuro(state.householdExpenses),
        description: 'Total shared household expenses.',
      ),
      _FormulaVarSpec(
        name: 'householdMembers',
        value: '$members',
        description: 'Number of household members (divisor).',
      ),
      _FormulaVarSpec(
        name: 'household',
        value: fmtEuro(household),
        description: 'householdExpenses / householdMembers.',
      ),
      _FormulaVarSpec(
        name: 'Surplus',
        value: fmtEuro(surplus),
        description: 'max(0, DiscretionaryIncome − household).',
      ),
    ];

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainerLow,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(Icons.functions, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'Contribution Formula',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: isValid
                      ? scheme.secondaryContainer
                      : scheme.errorContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  isValid ? 'Valid' : 'Check syntax',
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: isValid
                        ? scheme.onSecondaryContainer
                        : scheme.onErrorContainer,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          Text(
            'Formula expression',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 6),
          GestureDetector(
            behavior: HitTestBehavior.translucent,
            onDoubleTap: onResetFormula,
            child: TextField(
              controller: formulaController,
              maxLines: 2,
              minLines: 2,
              style: theme.textTheme.bodySmall?.copyWith(
                fontFamily: 'monospace',
                color: scheme.onSurface,
                height: 1.45,
              ),
              decoration: InputDecoration(
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                errorText: formulaError.isNotEmpty ? formulaError : null,
                filled: true,
                fillColor: scheme.surfaceContainer,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: scheme.outlineVariant),
                ),
                enabledBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: scheme.outlineVariant),
                ),
                focusedBorder: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                  borderSide: BorderSide(color: scheme.primary, width: 1.5),
                ),
              ),
              onChanged: (val) {
                context.read<PersonalBudgetCubit>().updateFormula(val);
              },
            ),
          ),
          const SizedBox(height: 14),
          Text(
            'Available variables (tap to insert)',
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 8),
          Container(
            decoration: BoxDecoration(
              color: scheme.surfaceContainer,
              borderRadius: BorderRadius.circular(12),
              border: Border.all(color: scheme.outlineVariant),
            ),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                for (var i = 0; i < variables.length; i++) ...[
                  _VariableRow(
                    spec: variables[i],
                    onTap: () => _insertVariable(context, variables[i].name),
                  ),
                  if (i < variables.length - 1)
                    Divider(height: 1, color: scheme.outlineVariant),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FormulaVarSpec {
  final String name;
  final String value;
  final String description;

  const _FormulaVarSpec({
    required this.name,
    required this.value,
    required this.description,
  });
}

class _VariableRow extends StatelessWidget {
  final _FormulaVarSpec spec;
  final VoidCallback onTap;

  const _VariableRow({required this.spec, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 3,
                  ),
                  decoration: BoxDecoration(
                    color: scheme.secondaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    spec.name,
                    style: TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: scheme.onSecondaryContainer,
                    ),
                  ),
                ),
                const Spacer(),
                Text(
                  spec.value,
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: 12,
                    fontWeight: FontWeight.w500,
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: 5),
            Text(
              spec.description,
              style: theme.textTheme.bodySmall?.copyWith(
                color: scheme.onSurfaceVariant,
                height: 1.35,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
