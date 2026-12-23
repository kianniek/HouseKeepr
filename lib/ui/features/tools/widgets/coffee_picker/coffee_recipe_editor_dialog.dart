import 'package:flutter/material.dart';
import 'package:housekeepr/models/coffee_recipe.dart';
import 'package:housekeepr/ui/common/widgets/color_picker.dart';

class CoffeeRecipeDraft {
  final String name;
  final String description;
  final int defaultYield;
  final List<CoffeeIngredient> layers;
  final List<BrewStep> brewSteps;

  const CoffeeRecipeDraft({
    required this.name,
    required this.description,
    required this.defaultYield,
    required this.layers,
    required this.brewSteps,
  });
}

class CoffeeRecipeEditorDialog extends StatefulWidget {
  final String title;
  final String initialName;
  final String initialDescription;
  final int initialYield;
  final bool showYield;
  final List<CoffeeIngredient> initialLayers;
  final List<BrewStep> initialBrewSteps;

  const CoffeeRecipeEditorDialog({
    super.key,
    required this.title,
    this.initialName = '',
    this.initialDescription = '',
    this.initialYield = 240,
    this.showYield = false,
    this.initialLayers = const [],
    this.initialBrewSteps = const [],
  });

  @override
  State<CoffeeRecipeEditorDialog> createState() =>
      _CoffeeRecipeEditorDialogState();
}

class _CoffeeRecipeEditorDialogState extends State<CoffeeRecipeEditorDialog> {
  late final TextEditingController _nameController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _yieldController;
  late final List<_IngredientDraft> _layers;
  late final List<_StepDraft> _steps;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(text: widget.initialName);
    _descriptionController = TextEditingController(
      text: widget.initialDescription,
    );
    _yieldController = TextEditingController(text: '${widget.initialYield}');
    _layers = widget.initialLayers
        .map(_IngredientDraft.fromIngredient)
        .toList();
    if (_layers.isEmpty) {
      _layers.add(_IngredientDraft(name: 'Espresso', ratio: 1));
    }
    _steps = widget.initialBrewSteps.map(_StepDraft.fromStep).toList();
  }

  @override
  void dispose() {
    _nameController.dispose();
    _descriptionController.dispose();
    _yieldController.dispose();
    for (final layer in _layers) {
      layer.dispose();
    }
    for (final step in _steps) {
      step.dispose();
    }
    super.dispose();
  }

  void _submit() {
    final name = _nameController.text.trim();
    final description = _descriptionController.text.trim();
    final defaultYield = int.tryParse(_yieldController.text.trim());
    final layers = _layers
        .where(
          (layer) =>
              layer.nameController.text.trim().isNotEmpty && layer.ratio > 0,
        )
        .toList();
    final steps = _steps
        .where((step) => step.titleController.text.trim().isNotEmpty)
        .map(
          (step) => BrewStep(
            index: _steps.indexOf(step) + 1,
            title: step.titleController.text.trim(),
            description: step.descriptionController.text.trim(),
            durationSeconds: step.durationSeconds,
            targetTemperatureCelsius: step.targetTemperatureCelsius,
          ),
        )
        .toList();
    if (name.isEmpty ||
        defaultYield == null ||
        defaultYield <= 0 ||
        layers.isEmpty) {
      return;
    }
    Navigator.pop(
      context,
      CoffeeRecipeDraft(
        name: name,
        description: description,
        defaultYield: defaultYield,
        layers: layers
            .map(
              (layer) => CoffeeIngredient(
                id: layer.nameController.text.trim().toLowerCase().replaceAll(
                  RegExp(r'[^a-z0-9]+'),
                  '-',
                ),
                name: layer.nameController.text.trim(),
                color: layer.colorValue,
                partsRatio: layer.ratio,
                unitLabel:
                    '${layer.ratio}x ${layer.nameController.text.trim()}',
              ),
            )
            .toList(),
        brewSteps: steps,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return AlertDialog(
      title: Text(widget.title),
      content: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            TextField(
              controller: _nameController,
              autofocus: true,
              decoration: const InputDecoration(labelText: 'Recipe name'),
            ),
            TextField(
              controller: _descriptionController,
              maxLines: 3,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            if (widget.showYield)
              TextField(
                controller: _yieldController,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(
                  labelText: 'Default yield (ml)',
                ),
              ),
            const SizedBox(height: 12),
            ..._layers.asMap().entries.map(
              (entry) => Padding(
                padding: const EdgeInsets.only(bottom: 8.0),
                child: Row(
                  children: [
                    Expanded(
                      flex: 3,
                      child: TextField(
                        controller: entry.value.nameController,
                        decoration: const InputDecoration(
                          labelText: 'Ingredient',
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: TextField(
                        keyboardType: const TextInputType.numberWithOptions(
                          decimal: true,
                        ),
                        controller: entry.value.ratioController,
                        decoration: const InputDecoration(labelText: 'Ratio'),
                      ),
                    ),
                    const SizedBox(width: 8),
                    SizedBox(
                      width: 48,
                      height: 48,
                      child: ValueListenableBuilder<Color>(
                        valueListenable: entry.value.colorController,
                        builder: (context, color, child) => InkWell(
                          onTap: () async {
                            final pickedColor = await showRestrictedColorPicker(
                              context,
                              color: color,
                              availableColors: CoffeeIngredient.coffeePalette,
                            );

                            if (pickedColor != null &&
                                mounted &&
                                _layers.contains(entry.value)) {
                              entry.value.overrideColor(pickedColor);
                            }
                          },
                          child: Container(
                            decoration: BoxDecoration(
                              color: color,
                              borderRadius: BorderRadius.circular(8),
                              border: Border.all(
                                color: Theme.of(
                                  context,
                                ).colorScheme.outlineVariant,
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    IconButton(
                      onPressed: _layers.length == 1
                          ? null
                          : () {
                              setState(() {
                                final removed = _layers.removeAt(entry.key);
                                removed.dispose();
                              });
                            },
                      icon: const Icon(Icons.remove_circle_outline),
                    ),
                  ],
                ),
              ),
            ),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton.icon(
                onPressed: () => setState(
                  () => _layers.add(
                    _IngredientDraft(name: 'Ingredient', ratio: 1),
                  ),
                ),
                icon: const Icon(Icons.add),
                label: const Text('Add ingredient'),
              ),
            ),
            const Divider(height: 28),
            Row(
              children: [
                Text(
                  'Brew steps',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Add brew step',
                  onPressed: () => setState(() {
                    _steps.add(_StepDraft(title: 'New step'));
                  }),
                  icon: const Icon(Icons.add_circle_outline),
                ),
              ],
            ),
            if (_steps.isEmpty)
              const Align(
                alignment: Alignment.centerLeft,
                child: Text('Add steps to create a brew guide.'),
              )
            else
              ..._steps.asMap().entries.map(
                (entry) => _CoffeeStepEditor(
                  number: entry.key + 1,
                  step: entry.value,
                  onRemove: () => setState(() {
                    final removed = _steps.removeAt(entry.key);
                    removed.dispose();
                  }),
                ),
              ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: _submit,
          child: Text(widget.showYield ? 'Save' : 'Add recipe'),
        ),
      ],
    );
  }
}

class _IngredientDraft {
  final TextEditingController nameController;
  final TextEditingController ratioController;
  final ValueNotifier<Color> colorController;
  bool colorOverridden = false;

  _IngredientDraft({
    required String name,
    required double ratio,
    int color = 0xFF9E9E9E,
  }) : nameController = TextEditingController(text: name),
       ratioController = TextEditingController(text: '$ratio'),
       colorController = ValueNotifier<Color>(Color(color)) {
    nameController.addListener(_updateColorForName);
  }

  factory _IngredientDraft.fromIngredient(CoffeeIngredient ingredient) =>
      _IngredientDraft(
        name: ingredient.name,
        ratio: ingredient.partsRatio,
        color: ingredient.color,
      );

  double get ratio => double.tryParse(ratioController.text) ?? 1;

  int get colorValue => colorController.value.toARGB32();

  void overrideColor(Color color) {
    colorOverridden = true;
    colorController.value = color;
  }

  void _updateColorForName() {
    if (colorOverridden) return;
    colorController.value = CoffeeColorMapper.getColorForName(
      nameController.text,
      defaultColor: colorController.value,
    );
  }

  void dispose() {
    nameController.removeListener(_updateColorForName);
    nameController.dispose();
    ratioController.dispose();
    colorController.dispose();
  }
}

class _StepDraft {
  final TextEditingController titleController;
  final TextEditingController descriptionController;
  final TextEditingController durationController;
  final TextEditingController temperatureController;

  _StepDraft({
    required String title,
    String description = '',
    int? durationSeconds,
    int? targetTemperatureCelsius,
  }) : titleController = TextEditingController(text: title),
       descriptionController = TextEditingController(text: description),
       durationController = TextEditingController(
         text: durationSeconds?.toString() ?? '',
       ),
       temperatureController = TextEditingController(
         text: targetTemperatureCelsius?.toString() ?? '',
       );

  factory _StepDraft.fromStep(BrewStep step) => _StepDraft(
    title: step.title,
    description: step.description,
    durationSeconds: step.durationSeconds,
    targetTemperatureCelsius: step.targetTemperatureCelsius,
  );

  int? get durationSeconds => int.tryParse(durationController.text.trim());

  int? get targetTemperatureCelsius =>
      int.tryParse(temperatureController.text.trim());

  void dispose() {
    titleController.dispose();
    descriptionController.dispose();
    durationController.dispose();
    temperatureController.dispose();
  }
}

class _CoffeeStepEditor extends StatelessWidget {
  final int number;
  final _StepDraft step;
  final VoidCallback onRemove;

  const _CoffeeStepEditor({
    required this.number,
    required this.step,
    required this.onRemove,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 4, 4, 8),
        child: Column(
          children: [
            Row(
              children: [
                Text(
                  'Step $number',
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                IconButton(
                  tooltip: 'Remove step',
                  onPressed: onRemove,
                  icon: const Icon(Icons.remove_circle_outline),
                ),
              ],
            ),
            TextField(
              controller: step.titleController,
              decoration: const InputDecoration(labelText: 'Step title'),
            ),
            TextField(
              controller: step.descriptionController,
              maxLines: 2,
              decoration: const InputDecoration(labelText: 'Description'),
            ),
            Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: step.durationController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Duration (seconds)',
                    ),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: TextField(
                    controller: step.temperatureController,
                    keyboardType: TextInputType.number,
                    decoration: const InputDecoration(
                      labelText: 'Temperature (C)',
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
