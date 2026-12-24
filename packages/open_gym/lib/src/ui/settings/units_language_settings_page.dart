import 'package:flutter/material.dart';

import '../../models/server_connection.dart';
import '../../state/open_gym_controller.dart';
import '../../state/personal_record_service.dart';

/// Units, 1RM formula, volume calculation rules, About You profile, and daily weigh-in.
class UnitsLanguageSettingsPage extends StatelessWidget {
  const UnitsLanguageSettingsPage({super.key, required this.controller});

  final OpenGymController controller;

  Future<void> _editBirthYear(
    BuildContext context,
    OpenGymPreferences prefs,
  ) async {
    final textCtrl = TextEditingController(
      text: prefs.aboutYouBirthYear?.toString() ?? '',
    );
    final result = await showDialog<int>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Year of birth'),
        content: TextField(
          controller: textCtrl,
          keyboardType: TextInputType.number,
          autofocus: true,
          decoration: const InputDecoration(
            hintText: 'e.g. 1995',
            border: OutlineInputBorder(),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = int.tryParse(textCtrl.text.trim());
              if (parsed != null && parsed >= 1900 && parsed <= 2025) {
                Navigator.of(ctx).pop(parsed);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != null) {
      await controller.savePreferences(
        prefs.copyWith(aboutYouBirthYear: result),
      );
    }
  }

  Future<void> _editDailyWeighIn(
    BuildContext context,
    OpenGymPreferences prefs,
  ) async {
    final textCtrl = TextEditingController(
      text: prefs.dailyWeighInValue?.toString() ?? '',
    );
    final result = await showDialog<double>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Daily weigh-in value (${prefs.weightUnit})'),
        content: TextField(
          controller: textCtrl,
          keyboardType: const TextInputType.numberWithOptions(decimal: true),
          autofocus: true,
          decoration: InputDecoration(
            hintText: prefs.usePounds ? 'e.g. 175.0' : 'e.g. 79.5',
            border: const OutlineInputBorder(),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () {
              final parsed = double.tryParse(textCtrl.text.trim());
              if (parsed != null && parsed > 0 && parsed < 1000) {
                Navigator.of(ctx).pop(parsed);
              }
            },
            child: const Text('Save'),
          ),
        ],
      ),
    );
    if (result != null) {
      await controller.savePreferences(
        prefs.copyWith(dailyWeighInValue: result),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final prefs = controller.preferences;
        final decimals = prefs.weightDecimals == 2 ? 2 : 1;
        final speed = prefs.speedUnit == 'mph' ? 'mph' : 'km/h';
        final sex = prefs.aboutYouSex ?? 'unspecified';

        return Scaffold(
          appBar: AppBar(title: const Text('Units & language')),
          body: ListView(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Weight unit',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<bool>(
                        segments: const <ButtonSegment<bool>>[
                          ButtonSegment<bool>(value: false, label: Text('kg')),
                          ButtonSegment<bool>(value: true, label: Text('lb')),
                        ],
                        selected: <bool>{prefs.usePounds},
                        onSelectionChanged: (sel) => controller.savePreferences(
                          prefs.copyWith(usePounds: sel.first),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Weight decimals',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<int>(
                        segments: const <ButtonSegment<int>>[
                          ButtonSegment<int>(value: 1, label: Text('0.5')),
                          ButtonSegment<int>(value: 2, label: Text('0.25')),
                        ],
                        selected: <int>{decimals},
                        onSelectionChanged: (sel) => controller.savePreferences(
                          prefs.copyWith(weightDecimals: sel.first),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      'Speed unit',
                      style: Theme.of(context).textTheme.bodyLarge,
                    ),
                    const SizedBox(height: 8),
                    SizedBox(
                      width: double.infinity,
                      child: SegmentedButton<String>(
                        segments: const <ButtonSegment<String>>[
                          ButtonSegment<String>(
                            value: 'km/h',
                            label: Text('km/h'),
                          ),
                          ButtonSegment<String>(
                            value: 'mph',
                            label: Text('mph'),
                          ),
                        ],
                        selected: <String>{speed},
                        onSelectionChanged: (sel) => controller.savePreferences(
                          prefs.copyWith(speedUnit: sel.first),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ListTile(
                title: const Text('1RM formula'),
                subtitle: Text(OneRmEstimator.displayName(prefs.oneRmFormula)),
                trailing: DropdownButton<String>(
                  value: OneRmEstimator.formulaKeys.contains(prefs.oneRmFormula)
                      ? prefs.oneRmFormula
                      : 'epley',
                  items: OneRmEstimator.formulaKeys
                      .map(
                        (k) => DropdownMenuItem<String>(
                          value: k,
                          child: Text(OneRmEstimator.displayName(k)),
                        ),
                      )
                      .toList(),
                  onChanged: (v) {
                    if (v != null) {
                      controller.savePreferences(
                        prefs.copyWith(oneRmFormula: v),
                      );
                    }
                  },
                ),
              ),
              const Divider(),
              SwitchListTile(
                title: const Text('Count warm-ups in volume'),
                subtitle: const Text(
                  'Include warm-up set tonnage in workout & weekly volume',
                ),
                value: prefs.countWarmupsInVolume,
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(countWarmupsInVolume: v),
                ),
              ),
              SwitchListTile(
                title: const Text('Count body weight in bodyweight lifts'),
                subtitle: const Text(
                  'Add latest body weight to pull-ups, dips, and push-ups',
                ),
                value: prefs.countBodyweightInLifts,
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(countBodyweightInLifts: v),
                ),
              ),
              const Divider(),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
                child: Text(
                  'About you',
                  style: Theme.of(context).textTheme.labelLarge?.copyWith(
                    color: Theme.of(context).colorScheme.primary,
                  ),
                ),
              ),
              ListTile(
                title: const Text('Sex'),
                subtitle: Text(
                  sex == 'male'
                      ? 'Male'
                      : sex == 'female'
                      ? 'Female'
                      : 'Not specified',
                ),
                trailing: DropdownButton<String>(
                  value: const <String>['male', 'female', 'unspecified']
                          .contains(sex)
                      ? sex
                      : 'unspecified',
                  items: const <DropdownMenuItem<String>>[
                    DropdownMenuItem<String>(
                      value: 'unspecified',
                      child: Text('Not specified'),
                    ),
                    DropdownMenuItem<String>(value: 'male', child: Text('Male')),
                    DropdownMenuItem<String>(
                      value: 'female',
                      child: Text('Female'),
                    ),
                  ],
                  onChanged: (v) {
                    if (v != null) {
                      controller.savePreferences(
                        prefs.copyWith(aboutYouSex: v),
                      );
                    }
                  },
                ),
              ),
              ListTile(
                title: const Text('Year of birth'),
                subtitle: Text(
                  prefs.aboutYouBirthYear != null
                      ? '${prefs.aboutYouBirthYear}'
                      : 'Not set',
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _editBirthYear(context, prefs),
              ),
              ListTile(
                title: const Text('Daily weigh-in value'),
                subtitle: Text(
                  prefs.dailyWeighInValue != null
                      ? '${prefs.dailyWeighInValue} ${prefs.weightUnit}'
                      : 'Use latest logged weigh-in',
                ),
                trailing: const Icon(Icons.edit_outlined),
                onTap: () => _editDailyWeighIn(context, prefs),
              ),
            ],
          ),
        );
      },
    );
  }
}
