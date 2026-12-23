import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:housekeepr/core/extensions.dart';

import '../../../../../cubits/personal_budget_cubit.dart';
import '../../../../../cubits/personal_budget_state.dart';

class PersonalBudgetInputCard extends StatelessWidget {
  final TextEditingController salaryController;
  final TextEditingController fixedCostsController;
  final TextEditingController rentController;
  final TextEditingController servicesController;
  final TextEditingController insuranceController;
  final TextEditingController internetController;
  final TextEditingController electricityController;
  final TextEditingController waterController;
  final TextEditingController householdMembersController;
  final void Function(String fieldKey) onResetField;

  const PersonalBudgetInputCard({
    super.key,
    required this.salaryController,
    required this.fixedCostsController,
    required this.rentController,
    required this.servicesController,
    required this.insuranceController,
    required this.internetController,
    required this.electricityController,
    required this.waterController,
    required this.householdMembersController,
    required this.onResetField,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final cubit = context.read<PersonalBudgetCubit>();
    final state = context.watch<PersonalBudgetCubit>().state;

    final discretionary = state.salary - state.fixedCosts;
    final totalHousehold = state.householdExpenses;
    final members = state.householdMembers > 0 ? state.householdMembers : 1;
    final baseShare = totalHousehold / members;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Section 1: Income & Personal Costs
        _BudgetSectionCard(
          icon: Icons.account_balance_wallet_outlined,
          title: 'Income & Personal Costs',
          badge:
              '${discretionary.toCurrency(symbol: kCurrencySymbol, fractionDigits: 2, trimTrailingZeros: true)} net',
          badgeColor: scheme.surfaceContainerHigh,
          badgeTextColor: scheme.onSurfaceVariant,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _BudgetNumberField(
                      controller: salaryController,
                      labelText: 'Monthly Salary',
                      prefixText: kCurrencySymbol,
                      onDoubleTap: () => onResetField('salary'),
                      onChanged: (val) =>
                          cubit.updateSalary(double.tryParse(val) ?? 0.0),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _BudgetNumberField(
                      controller: fixedCostsController,
                      labelText: 'Fixed Costs',
                      prefixText: kCurrencySymbol,
                      onDoubleTap: () => onResetField('fixedCosts'),
                      onChanged: (val) =>
                          cubit.updateFixedCosts(double.tryParse(val) ?? 0.0),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Text(
                'Fixed costs cover personal subscriptions and recurring bills before shared household expenses.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  height: 1.35,
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 14),
        // Section 2: Shared Household Expenses
        _BudgetSectionCard(
          icon: Icons.home_outlined,
          title: 'Household Expenses',
          badge:
              '${totalHousehold.toCurrency(symbol: kCurrencySymbol, fractionDigits: 2, trimTrailingZeros: true)} total',
          badgeColor: scheme.secondaryContainer,
          badgeTextColor: scheme.onSecondaryContainer,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Expanded(
                    child: _BudgetNumberField(
                      controller: rentController,
                      labelText: 'Rent',
                      prefixText: kCurrencySymbol,
                      onDoubleTap: () => onResetField('rent'),
                      onChanged: (val) =>
                          cubit.updateRent(double.tryParse(val) ?? 0.0),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _BudgetNumberField(
                      controller: servicesController,
                      labelText: 'Services',
                      prefixText: kCurrencySymbol,
                      onDoubleTap: () => onResetField('services'),
                      onChanged: (val) =>
                          cubit.updateServices(double.tryParse(val) ?? 0.0),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _BudgetNumberField(
                      controller: insuranceController,
                      labelText: 'Insurance',
                      prefixText: kCurrencySymbol,
                      onDoubleTap: () => onResetField('insurance'),
                      onChanged: (val) =>
                          cubit.updateInsurance(double.tryParse(val) ?? 0.0),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _BudgetNumberField(
                      controller: internetController,
                      labelText: 'Internet',
                      prefixText: kCurrencySymbol,
                      onDoubleTap: () => onResetField('internet'),
                      onChanged: (val) =>
                          cubit.updateInternet(double.tryParse(val) ?? 0.0),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: _BudgetNumberField(
                      controller: electricityController,
                      labelText: 'Electricity',
                      prefixText: kCurrencySymbol,
                      onDoubleTap: () => onResetField('electricity'),
                      onChanged: (val) =>
                          cubit.updateElectricity(double.tryParse(val) ?? 0.0),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: _BudgetNumberField(
                      controller: waterController,
                      labelText: 'Water',
                      prefixText: kCurrencySymbol,
                      onDoubleTap: () => onResetField('water'),
                      onChanged: (val) =>
                          cubit.updateWater(double.tryParse(val) ?? 0.0),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Divider(height: 1, color: scheme.outlineVariant),
              const SizedBox(height: 12),
              _MembersStepperRow(
                controller: householdMembersController,
                state: state,
                baseShare: baseShare,
                onDoubleTapReset: () => onResetField('householdMembers'),
                onChangedCount: (count) =>
                    cubit.updateHouseholdMembers(count < 1 ? 1 : count),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _BudgetSectionCard extends StatelessWidget {
  final IconData icon;
  final String title;
  final String badge;
  final Color badgeColor;
  final Color badgeTextColor;
  final Widget child;

  const _BudgetSectionCard({
    required this.icon,
    required this.title,
    required this.badge,
    required this.badgeColor,
    required this.badgeTextColor,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: scheme.surfaceContainer,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: scheme.outlineVariant),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Icon(icon, size: 18, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  title,
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                    color: scheme.onSurface,
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 4,
                ),
                decoration: BoxDecoration(
                  color: badgeColor,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  badge,
                  style: theme.textTheme.labelSmall?.copyWith(
                    color: badgeTextColor,
                    fontWeight: FontWeight.w600,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          child,
        ],
      ),
    );
  }
}

class _BudgetNumberField extends StatelessWidget {
  final TextEditingController controller;
  final String labelText;
  final String? prefixText;
  final VoidCallback onDoubleTap;
  final ValueChanged<String> onChanged;

  const _BudgetNumberField({
    required this.controller,
    required this.labelText,
    this.prefixText,
    required this.onDoubleTap,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onDoubleTap: onDoubleTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            labelText,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelSmall?.copyWith(
              color: scheme.onSurfaceVariant,
              fontWeight: FontWeight.w500,
            ),
          ),
          const SizedBox(height: 4),
          TextField(
            controller: controller,
            keyboardType: const TextInputType.numberWithOptions(decimal: true),
            style: theme.textTheme.bodyMedium?.copyWith(
              color: scheme.onSurface,
              fontFeatures: const [FontFeature.tabularFigures()],
            ),
            decoration: InputDecoration(
              isDense: true,
              contentPadding: const EdgeInsets.symmetric(
                horizontal: 12,
                vertical: 10,
              ),
              prefixText: prefixText != null ? '$prefixText ' : null,
              prefixStyle: theme.textTheme.bodyMedium?.copyWith(
                color: scheme.onSurfaceVariant,
              ),
              filled: true,
              fillColor: scheme.surfaceContainerLow,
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
            onChanged: onChanged,
          ),
        ],
      ),
    );
  }
}

class _MembersStepperRow extends StatelessWidget {
  final TextEditingController controller;
  final PersonalBudgetState state;
  final double baseShare;
  final VoidCallback onDoubleTapReset;
  final ValueChanged<int> onChangedCount;

  const _MembersStepperRow({
    required this.controller,
    required this.state,
    required this.baseShare,
    required this.onDoubleTapReset,
    required this.onChangedCount,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final current = state.householdMembers > 0 ? state.householdMembers : 1;

    return Row(
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Household Members',
                style: theme.textTheme.labelLarge?.copyWith(
                  color: scheme.onSurface,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 2),
              Text(
                '${baseShare.toCurrency(symbol: kCurrencySymbol, fractionDigits: 2, trimTrailingZeros: false)} base share per member',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: scheme.onSurfaceVariant,
                  fontFeatures: const [FontFeature.tabularFigures()],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(width: 8),
        _MemberStepButton(
          icon: Icons.remove,
          tooltip: 'Decrease household members',
          onTap: () {
            final next = (current - 1).clamp(1, 99);
            controller.text = next.toString();
            onChangedCount(next);
          },
        ),
        const SizedBox(width: 6),
        GestureDetector(
          onDoubleTap: onDoubleTapReset,
          child: SizedBox(
            width: 48,
            child: TextField(
              controller: controller,
              textAlign: TextAlign.center,
              keyboardType: TextInputType.number,
              style: theme.textTheme.titleMedium?.copyWith(
                fontWeight: FontWeight.w600,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
              decoration: InputDecoration(
                isDense: true,
                contentPadding: const EdgeInsets.symmetric(
                  horizontal: 6,
                  vertical: 8,
                ),
                filled: true,
                fillColor: scheme.surfaceContainerLow,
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
              onChanged: (val) => onChangedCount(int.tryParse(val) ?? 1),
            ),
          ),
        ),
        const SizedBox(width: 6),
        _MemberStepButton(
          icon: Icons.add,
          tooltip: 'Increase household members',
          onTap: () {
            final next = (current + 1).clamp(1, 99);
            controller.text = next.toString();
            onChangedCount(next);
          },
        ),
      ],
    );
  }
}

class _MemberStepButton extends StatelessWidget {
  final IconData icon;
  final String tooltip;
  final VoidCallback onTap;

  const _MemberStepButton({
    required this.icon,
    required this.tooltip,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surfaceContainerHigh,
      shape: CircleBorder(side: BorderSide(color: scheme.outlineVariant)),
      child: InkWell(
        onTap: onTap,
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
