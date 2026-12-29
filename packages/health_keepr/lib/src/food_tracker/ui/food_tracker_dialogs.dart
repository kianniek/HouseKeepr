part of 'food_tracker_screen.dart';

class _EditDailyGoalDialog extends StatefulWidget {
  const _EditDailyGoalDialog({required this.initialGoal});
  final double initialGoal;

  @override
  State<_EditDailyGoalDialog> createState() => _EditDailyGoalDialogState();
}

class _EditDailyGoalDialogState extends State<_EditDailyGoalDialog> {
  late final TextEditingController _controller;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(
      text: widget.initialGoal.round().toString(),
    );
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Daily Calorie Goal'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: 'Goal (kcal)',
          suffixText: 'kcal',
          border: const OutlineInputBorder(),
          errorText: _errorText,
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final parsed = double.tryParse(
              _controller.text.trim().replaceAll(',', '.'),
            );
            if (parsed == null || !parsed.isFinite || parsed <= 0) {
              setState(() {
                _errorText = 'Enter a calorie goal greater than 0.';
              });
              return;
            }
            Navigator.of(context).pop(parsed);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _EditMealLogDialog extends StatefulWidget {
  const _EditMealLogDialog({required this.log});
  final MealLog log;

  @override
  State<_EditMealLogDialog> createState() => _EditMealLogDialogState();
}

class _EditMealLogDialogState extends State<_EditMealLogDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _gramsController;
  late final TextEditingController _kcalController;
  late MealType _selectedMealType;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.log.foodName);
    _gramsController = TextEditingController(
      text: widget.log.servingGrams.round().toString(),
    );
    _kcalController = TextEditingController(
      text: widget.log.kcal.round().toString(),
    );
    _selectedMealType = widget.log.mealType;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _gramsController.dispose();
    _kcalController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Edit Meal'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Food name',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _gramsController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: const InputDecoration(
                labelText: 'Serving (g)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _kcalController,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Calories (kcal)',
                border: const OutlineInputBorder(),
                errorText: _errorText,
              ),
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: MealType.values.map((mealType) {
                return ChoiceChip(
                  label: Text(mealType.label),
                  selected: _selectedMealType == mealType,
                  onSelected: (_) =>
                      setState(() => _selectedMealType = mealType),
                );
              }).toList(),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final name = _nameController.text.trim();
            final grams = double.tryParse(
              _gramsController.text.trim().replaceAll(',', '.'),
            );
            final kcal = double.tryParse(
              _kcalController.text.trim().replaceAll(',', '.'),
            );
            if (name.isEmpty ||
                grams == null ||
                !grams.isFinite ||
                grams <= 0 ||
                kcal == null ||
                !kcal.isFinite ||
                kcal < 0) {
              setState(() {
                _errorText = 'Enter valid name, grams (>0), and kcal.';
              });
              return;
            }
            final scale = widget.log.servingGrams > 0
                ? grams / widget.log.servingGrams
                : 1.0;
            Navigator.of(context).pop(
              widget.log.copyWith(
                foodName: name,
                mealType: _selectedMealType,
                servingGrams: grams,
                kcal: kcal,
                proteinGrams: widget.log.proteinGrams * scale,
                carbsGrams: widget.log.carbsGrams * scale,
                fatGrams: widget.log.fatGrams * scale,
              ),
            );
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}

class _QuickAddMacrosDialog extends StatefulWidget {
  const _QuickAddMacrosDialog({
    required this.initialMealType,
    required this.targetDate,
  });

  final MealType initialMealType;
  final DateTime targetDate;

  @override
  State<_QuickAddMacrosDialog> createState() => _QuickAddMacrosDialogState();
}

class _QuickAddMacrosDialogState extends State<_QuickAddMacrosDialog> {
  final TextEditingController _nameController = TextEditingController(
    text: 'Quick Add',
  );
  final TextEditingController _kcalController = TextEditingController();
  final TextEditingController _proteinController = TextEditingController();
  final TextEditingController _carbsController = TextEditingController();
  final TextEditingController _fatController = TextEditingController();
  late MealType _selectedMealType;
  String? _errorText;

  @override
  void initState() {
    super.initState();
    _selectedMealType = widget.initialMealType;
  }

  @override
  void dispose() {
    _nameController.dispose();
    _kcalController.dispose();
    _proteinController.dispose();
    _carbsController.dispose();
    _fatController.dispose();
    super.dispose();
  }

  double _parseOrZero(String raw) {
    final v = double.tryParse(raw.trim().replaceAll(',', '.'));
    return (v != null && v.isFinite && v >= 0) ? v : 0.0;
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Quick Add Calories'),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            TextField(
              controller: _nameController,
              decoration: const InputDecoration(
                labelText: 'Label (optional)',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: _kcalController,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              decoration: InputDecoration(
                labelText: 'Calories (kcal)',
                suffixText: 'kcal',
                border: const OutlineInputBorder(),
                errorText: _errorText,
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: <Widget>[
                Expanded(
                  child: TextField(
                    controller: _proteinController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Protein (g)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: _carbsController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Carbs (g)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: TextField(
                    controller: _fatController,
                    keyboardType: const TextInputType.numberWithOptions(
                      decimal: true,
                    ),
                    decoration: const InputDecoration(
                      labelText: 'Fat (g)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: MealType.values.map((mealType) {
                return ChoiceChip(
                  label: Text(mealType.label),
                  selected: _selectedMealType == mealType,
                  onSelected: (_) =>
                      setState(() => _selectedMealType = mealType),
                );
              }).toList(),
            ),
          ],
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final kcal = double.tryParse(
              _kcalController.text.trim().replaceAll(',', '.'),
            );
            if (kcal == null || !kcal.isFinite || kcal <= 0) {
              setState(() => _errorText = 'Enter calories greater than 0.');
              return;
            }
            final name = _nameController.text.trim().isEmpty
                ? 'Quick Add'
                : _nameController.text.trim();
            final now = DateTime.now();
            final target = widget.targetDate.toLocal();
            final loggedAt = DateTime(
              target.year,
              target.month,
              target.day,
              now.hour,
              now.minute,
              now.second,
            );
            Navigator.of(context).pop(
              MealLog.create(
                foodName: name,
                mealType: _selectedMealType,
                servingGrams: 100,
                kcal: kcal,
                proteinGrams: _parseOrZero(_proteinController.text),
                carbsGrams: _parseOrZero(_carbsController.text),
                fatGrams: _parseOrZero(_fatController.text),
                loggedAt: loggedAt,
                estimationSource: 'quick_add',
              ),
            );
          },
          child: const Text('Add'),
        ),
      ],
    );
  }
}

class _SaveTemplateNameDialog extends StatefulWidget {
  const _SaveTemplateNameDialog({required this.defaultName});
  final String defaultName;

  @override
  State<_SaveTemplateNameDialog> createState() =>
      _SaveTemplateNameDialogState();
}

class _SaveTemplateNameDialogState extends State<_SaveTemplateNameDialog> {
  late final TextEditingController _controller;

  @override
  void initState() {
    super.initState();
    _controller = TextEditingController(text: widget.defaultName);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: const Text('Save Meal Template'),
      content: TextField(
        controller: _controller,
        autofocus: true,
        decoration: const InputDecoration(
          labelText: 'Template name',
          border: OutlineInputBorder(),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final name = _controller.text.trim();
            if (name.isEmpty) return;
            Navigator.of(context).pop(name);
          },
          child: const Text('Save'),
        ),
      ],
    );
  }
}
