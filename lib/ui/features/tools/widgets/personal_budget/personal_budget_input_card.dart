import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:housekeepr/core/extensions.dart';

import '../../../../../cubits/personal_budget_cubit.dart';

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

    return Card(
      elevation: 2,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: Padding(
        padding: const EdgeInsets.all(20.0),
        child: Column(
          children: [
            Text(
              'Income & Fixed Costs',
              style: theme.textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.bold,
              ),
            ),
            const SizedBox(height: 20),
            _BudgetNumberField(
              controller: salaryController,
              labelText: 'Monthly Salary',
              prefixText: '$kCurrencySymbol ',
              fillColor: scheme.surface,
              onDoubleTap: () => onResetField('salary'),
              onChanged: (val) =>
                  cubit.updateSalary(double.tryParse(val) ?? 0.0),
            ),
            const SizedBox(height: 16),
            _BudgetNumberField(
              controller: fixedCostsController,
              labelText:
                  'Fixed Monthly Costs (personal expenses, subscriptions, etc.)',
              prefixText: '$kCurrencySymbol ',
              fillColor: scheme.surface,
              onDoubleTap: () => onResetField('fixedCosts'),
              onChanged: (val) =>
                  cubit.updateFixedCosts(double.tryParse(val) ?? 0.0),
            ),
            const SizedBox(height: 32),
            _BudgetNumberField(
              controller: rentController,
              labelText: 'Rent',
              prefixText: '$kCurrencySymbol ',
              fillColor: scheme.surface,
              onDoubleTap: () => onResetField('rent'),
              onChanged: (val) => cubit.updateRent(double.tryParse(val) ?? 0.0),
            ),
            const SizedBox(height: 12),
            _BudgetNumberField(
              controller: servicesController,
              labelText: 'Services',
              prefixText: '$kCurrencySymbol ',
              fillColor: scheme.surface,
              onDoubleTap: () => onResetField('services'),
              onChanged: (val) =>
                  cubit.updateServices(double.tryParse(val) ?? 0.0),
            ),
            const SizedBox(height: 12),
            _BudgetNumberField(
              controller: insuranceController,
              labelText: 'Insurance ',
              prefixText: '$kCurrencySymbol ',
              fillColor: scheme.surface,
              onDoubleTap: () => onResetField('insurance'),
              onChanged: (val) =>
                  cubit.updateInsurance(double.tryParse(val) ?? 0.0),
            ),
            const SizedBox(height: 12),
            _BudgetNumberField(
              controller: internetController,
              labelText: 'Internet ',
              prefixText: '$kCurrencySymbol ',
              fillColor: scheme.surface,
              onDoubleTap: () => onResetField('internet'),
              onChanged: (val) =>
                  cubit.updateInternet(double.tryParse(val) ?? 0.0),
            ),
            const SizedBox(height: 12),
            _BudgetNumberField(
              controller: electricityController,
              labelText: 'Electricity ',
              prefixText: '$kCurrencySymbol ',
              fillColor: scheme.surface,
              onDoubleTap: () => onResetField('electricity'),
              onChanged: (val) =>
                  cubit.updateElectricity(double.tryParse(val) ?? 0.0),
            ),
            const SizedBox(height: 12),
            _BudgetNumberField(
              controller: waterController,
              labelText: 'Water ',
              prefixText: '$kCurrencySymbol ',
              fillColor: scheme.surface,
              onDoubleTap: () => onResetField('water'),
              onChanged: (val) =>
                  cubit.updateWater(double.tryParse(val) ?? 0.0),
            ),
            const SizedBox(height: 12),
            _BudgetNumberField(
              controller: householdMembersController,
              labelText: 'Household Members (divide by)',
              fillColor: scheme.surface,
              decimal: false,
              onDoubleTap: () => onResetField('householdMembers'),
              onChanged: (val) =>
                  cubit.updateHouseholdMembers(int.tryParse(val) ?? 1),
            ),
          ],
        ),
      ),
    );
  }
}

class _BudgetNumberField extends StatelessWidget {
  final TextEditingController controller;
  final String labelText;
  final String? prefixText;
  final Color fillColor;
  final bool decimal;
  final VoidCallback onDoubleTap;
  final ValueChanged<String> onChanged;

  const _BudgetNumberField({
    required this.controller,
    required this.labelText,
    this.prefixText,
    required this.fillColor,
    this.decimal = true,
    required this.onDoubleTap,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.translucent,
      onDoubleTap: onDoubleTap,
      child: TextField(
        controller: controller,
        keyboardType: decimal
            ? const TextInputType.numberWithOptions(decimal: true)
            : TextInputType.number,
        decoration: InputDecoration(
          labelText: labelText,
          prefixText: prefixText,
          border: OutlineInputBorder(borderRadius: BorderRadius.circular(8)),
          filled: true,
          fillColor: fillColor,
        ),
        onChanged: onChanged,
      ),
    );
  }
}
