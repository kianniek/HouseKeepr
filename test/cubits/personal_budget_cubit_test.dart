import 'package:flutter_test/flutter_test.dart';
import 'package:housekeepr/cubits/personal_budget_cubit.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  test(
    'PersonalBudgetCubit keeps dirty user edits when async load finishes',
    () async {
      SharedPreferences.setMockInitialValues({'pb_salary': 1000.0});
      final cubit = PersonalBudgetCubit();

      await cubit.updateSalary(4500.0);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(cubit.state.salary, 4500.0);
      await cubit.close();
    },
  );
}
