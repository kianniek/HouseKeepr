import 'package:flutter/material.dart';

import '../models/meal_type.dart';
import '../models/saved_meal_template.dart';
import '../storage/food_tracker_repository.dart';

/// Modal bottom sheet listing reusable [SavedMealTemplate]s for 1-tap logging.
class SavedMealTemplatesSheet extends StatefulWidget {
  const SavedMealTemplatesSheet({
    super.key,
    required this.repository,
    required this.initialMealType,
    required this.onLogTemplate,
  });

  final FoodTrackerRepository repository;
  final MealType initialMealType;
  final ValueChanged<SavedMealTemplate> onLogTemplate;

  @override
  State<SavedMealTemplatesSheet> createState() =>
      _SavedMealTemplatesSheetState();
}

class _SavedMealTemplatesSheetState extends State<SavedMealTemplatesSheet> {
  List<SavedMealTemplate> _templates = const <SavedMealTemplate>[];
  bool _loading = true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final loaded = await widget.repository.loadMealTemplates();
    if (!mounted) return;
    setState(() {
      _templates = loaded;
      _loading = false;
    });
  }

  Future<void> _delete(SavedMealTemplate template) async {
    await widget.repository.deleteMealTemplate(template.id);
    await _load();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  'Saved Meal Templates',
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close),
                  tooltip: 'Close',
                  onPressed: () => Navigator.of(context).pop(),
                ),
              ],
            ),
            const SizedBox(height: 8),
            if (_loading)
              const Padding(
                padding: EdgeInsets.all(24),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_templates.isEmpty)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 24),
                child: Text(
                  'No templates saved yet. Use the bookmark icon on any meal '
                  'card to save it for 1-tap logging.',
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              )
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 360),
                child: ListView.separated(
                  shrinkWrap: true,
                  itemCount: _templates.length,
                  separatorBuilder: (_, _) => const Divider(height: 1),
                  itemBuilder: (context, index) {
                    final template = _templates[index];
                    return ListTile(
                      contentPadding: EdgeInsets.zero,
                      title: Text(
                        template.name,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(
                        '${template.items.length} item(s) · '
                        '${template.totalKcal.round()} kcal · '
                        'P ${template.totalProteinGrams.round()}g · '
                        'C ${template.totalCarbsGrams.round()}g · '
                        'F ${template.totalFatGrams.round()}g',
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          IconButton(
                            icon: const Icon(Icons.delete_outline_rounded),
                            tooltip: 'Delete template',
                            onPressed: () => _delete(template),
                          ),
                          FilledButton.tonal(
                            onPressed: () {
                              Navigator.of(context).pop();
                              widget.onLogTemplate(template);
                            },
                            child: const Text('Log'),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
          ],
        ),
      ),
    );
  }
}
