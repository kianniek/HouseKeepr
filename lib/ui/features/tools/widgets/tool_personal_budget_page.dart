import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:housekeepr/core/extensions.dart';
import 'package:housekeepr/ui/common/design_tokens.dart';
import 'package:math_expressions/math_expressions.dart';

import '../../../../cubits/personal_budget_cubit.dart';
import '../../../../cubits/personal_budget_state.dart';
import 'personal_budget/personal_budget_formula_card.dart';
import 'personal_budget/personal_budget_input_card.dart';
import 'personal_budget/personal_budget_results_card.dart';

class PersonalBudgetPage extends StatelessWidget {
  const PersonalBudgetPage({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocProvider(
      create: (context) => PersonalBudgetCubit(),
      child: const _PersonalBudgetView(),
    );
  }
}

class _PersonalBudgetView extends StatefulWidget {
  const _PersonalBudgetView();

  @override
  State<_PersonalBudgetView> createState() => _PersonalBudgetViewState();
}

class _PersonalBudgetViewState extends State<_PersonalBudgetView> {
  final _salaryController = TextEditingController();
  final _fixedCostsController = TextEditingController();
  final _formulaController = TextEditingController();
  final _householdExpensesController = TextEditingController();
  final _householdMembersController = TextEditingController();
  final _rentController = TextEditingController();
  final _servicesController = TextEditingController();
  final _insuranceController = TextEditingController();
  final _internetController = TextEditingController();
  final _electricityController = TextEditingController();
  final _waterController = TextEditingController();

  String _formulaError = '';
  double _contribution = 0.0;
  double _leftover = 0.0;

  @override
  void initState() {
    super.initState();
    _syncControllers(context.read<PersonalBudgetCubit>().state);
  }

  void _syncControllers(PersonalBudgetState state) {
    if (double.tryParse(_salaryController.text) != state.salary) {
      _salaryController.text = state.salary > 0
          ? state.salary.toTrimmedFixed(0)
          : '';
    }
    if (double.tryParse(_fixedCostsController.text) != state.fixedCosts) {
      _fixedCostsController.text = state.fixedCosts > 0
          ? state.fixedCosts.toTrimmedFixed(0)
          : '';
    }
    if (double.tryParse(_householdExpensesController.text) !=
        state.householdExpenses) {
      _householdExpensesController.text = state.householdExpenses > 0
          ? state.householdExpenses.toTrimmedFixed(0)
          : '';
    }
    if (double.tryParse(_rentController.text) != state.rent) {
      _rentController.text = state.rent > 0 ? state.rent.toTrimmedFixed(2) : '';
    }
    if (double.tryParse(_servicesController.text) != state.services) {
      _servicesController.text = state.services > 0
          ? state.services.toTrimmedFixed(2)
          : '';
    }
    if (double.tryParse(_insuranceController.text) != state.insurance) {
      _insuranceController.text = state.insurance > 0
          ? state.insurance.toTrimmedFixed(2)
          : '';
    }
    if (double.tryParse(_internetController.text) != state.internet) {
      _internetController.text = state.internet > 0
          ? state.internet.toTrimmedFixed(2)
          : '';
    }
    if (double.tryParse(_electricityController.text) != state.electricity) {
      _electricityController.text = state.electricity > 0
          ? state.electricity.toTrimmedFixed(2)
          : '';
    }
    if (double.tryParse(_waterController.text) != state.water) {
      _waterController.text = state.water > 0
          ? state.water.toTrimmedFixed(2)
          : '';
    }
    if (int.tryParse(_householdMembersController.text) !=
        state.householdMembers) {
      _householdMembersController.text = state.householdMembers > 0
          ? state.householdMembers.toString()
          : '1';
    }
    if (_formulaController.text != state.formula) {
      _formulaController.text = state.formula;
    }
  }

  @override
  void dispose() {
    _salaryController.dispose();
    _fixedCostsController.dispose();
    _formulaController.dispose();
    _householdExpensesController.dispose();
    _householdMembersController.dispose();
    _rentController.dispose();
    _servicesController.dispose();
    _insuranceController.dispose();
    _internetController.dispose();
    _electricityController.dispose();
    _waterController.dispose();
    super.dispose();
  }

  void _resetFieldToDefault(String key) {
    final defaults = PersonalBudgetState.initial();
    final cubit = context.read<PersonalBudgetCubit>();
    switch (key) {
      case 'salary':
        cubit.updateSalary(defaults.salary);
        _salaryController.text = defaults.salary > 0
            ? defaults.salary.toTrimmedFixed(0)
            : '';
        break;
      case 'fixedCosts':
        cubit.updateFixedCosts(defaults.fixedCosts);
        _fixedCostsController.text = defaults.fixedCosts > 0
            ? defaults.fixedCosts.toTrimmedFixed(0)
            : '';
        break;
      case 'rent':
        cubit.updateRent(defaults.rent);
        _rentController.text = defaults.rent > 0
            ? defaults.rent.toTrimmedFixed(2)
            : '';
        break;
      case 'services':
        cubit.updateServices(defaults.services);
        _servicesController.text = defaults.services > 0
            ? defaults.services.toTrimmedFixed(2)
            : '';
        break;
      case 'insurance':
        cubit.updateInsurance(defaults.insurance);
        _insuranceController.text = defaults.insurance > 0
            ? defaults.insurance.toTrimmedFixed(2)
            : '';
        break;
      case 'internet':
        cubit.updateInternet(defaults.internet);
        _internetController.text = defaults.internet > 0
            ? defaults.internet.toTrimmedFixed(2)
            : '';
        break;
      case 'electricity':
        cubit.updateElectricity(defaults.electricity);
        _electricityController.text = defaults.electricity > 0
            ? defaults.electricity.toTrimmedFixed(2)
            : '';
        break;
      case 'water':
        cubit.updateWater(defaults.water);
        _waterController.text = defaults.water > 0
            ? defaults.water.toTrimmedFixed(2)
            : '';
        break;
      case 'householdMembers':
        cubit.updateHouseholdMembers(defaults.householdMembers);
        _householdMembersController.text = defaults.householdMembers > 0
            ? defaults.householdMembers.toString()
            : '1';
        break;
      case 'formula':
        cubit.updateFormula(defaults.formula);
        _formulaController.text = defaults.formula;
        break;
      default:
        break;
    }
  }

  String? _cachedFormulaSource;
  Expression? _cachedFormulaExp;

  void _calculate(PersonalBudgetState state) {
    _formulaError = '';
    final discretionaryIncome = state.salary - state.fixedCosts;
    try {
      if (_cachedFormulaSource != state.formula || _cachedFormulaExp == null) {
        _cachedFormulaExp = GrammarParser().parse(state.formula);
        _cachedFormulaSource = state.formula;
      }
      final exp = _cachedFormulaExp!;

      final cm = ContextModel();
      cm.bindVariable(Variable('salary'), Number(state.salary));
      cm.bindVariable(Variable('fixedCosts'), Number(state.fixedCosts));

      cm.bindVariable(
        Variable('householdExpenses'),
        Number(state.householdExpenses),
      );
      cm.bindVariable(
        Variable('householdMembers'),
        Number(state.householdMembers.toDouble()),
      );

      final household = state.householdMembers > 0
          ? state.householdExpenses / state.householdMembers
          : state.householdExpenses;
      cm.bindVariable(Variable('household'), Number(household));

      cm.bindVariable(
        Variable('DiscretionaryIncome'),
        Number(discretionaryIncome),
      );

      final surplus = discretionaryIncome - household;
      final positiveSurplus = surplus > 0 ? surplus : 0.0;
      cm.bindVariable(Variable('Surplus'), Number(positiveSurplus));

      // ignore: deprecated_member_use
      final evalResult = exp.evaluate(EvaluationType.REAL, cm);

      if (evalResult.isNaN || evalResult.isInfinite) {
        _formulaError = 'Invalid result';
        _contribution = 0.0;
      } else {
        _contribution = evalResult.toDouble();
        final minContribution = household;
        if (_contribution < minContribution) {
          _contribution = minContribution;
        }
      }
    } catch (e) {
      _formulaError = 'Syntax error in formula';
      _contribution = 0.0;
    }

    _leftover = discretionaryIncome - _contribution;
  }

  void _resetAllToDefaults() {
    for (final key in const [
      'salary',
      'fixedCosts',
      'rent',
      'services',
      'insurance',
      'internet',
      'electricity',
      'water',
      'householdMembers',
      'formula',
    ]) {
      _resetFieldToDefault(key);
    }
  }

  void _copyToClipboard(String value) {
    Clipboard.setData(ClipboardData(text: value));
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text('Copied to clipboard!'),
        duration: Duration(seconds: 2),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Personal Budget'),
        backgroundColor: scheme.surface,
        surfaceTintColor: Colors.transparent,
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Divider(height: 1, color: scheme.outlineVariant),
        ),
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: ActionChip(
              avatar: Icon(
                Icons.restart_alt,
                size: 16,
                color: scheme.onSecondaryContainer,
              ),
              label: const Text('Reset'),
              backgroundColor: scheme.secondaryContainer,
              side: BorderSide.none,
              shape: const StadiumBorder(),
              labelStyle: theme.textTheme.labelMedium?.copyWith(
                color: scheme.onSecondaryContainer,
                fontWeight: FontWeight.w600,
              ),
              onPressed: _resetAllToDefaults,
            ),
          ),
        ],
      ),
      backgroundColor: theme.scaffoldBackgroundColor,
      body: BlocConsumer<PersonalBudgetCubit, PersonalBudgetState>(
        listener: (context, state) {
          _syncControllers(state);
        },
        builder: (context, state) {
          _calculate(state);

          return SingleChildScrollView(
            padding: EdgeInsetsDirectional.fromSTEB(
              AppSpacing.card,
              AppSpacing.card,
              AppSpacing.card,
              AppSpacing.stackLg + MediaQuery.paddingOf(context).bottom,
            ),
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(
                  maxWidth: AppSizing.maxContentForm,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    PersonalBudgetResultsCard(
                      contribution: _contribution,
                      leftover: _leftover,
                      onCopy: _copyToClipboard,
                    ),
                    const SizedBox(height: AppSpacing.card),
                    PersonalBudgetInputCard(
                      salaryController: _salaryController,
                      fixedCostsController: _fixedCostsController,
                      rentController: _rentController,
                      servicesController: _servicesController,
                      insuranceController: _insuranceController,
                      internetController: _internetController,
                      electricityController: _electricityController,
                      waterController: _waterController,
                      householdMembersController: _householdMembersController,
                      onResetField: _resetFieldToDefault,
                    ),
                    const SizedBox(height: 14),
                    PersonalBudgetFormulaCard(
                      formulaController: _formulaController,
                      formulaError: _formulaError,
                      onResetFormula: () => _resetFieldToDefault('formula'),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}
