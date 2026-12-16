import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../../core/widget_settings.dart';
import '../../../../../services/theme_controller.dart';
import '../../../../../services/widget_service.dart';
import '../../../../common/app_theme.dart';
import '../../../../common/widgets/color_picker.dart';

class WidgetThemeSection extends StatefulWidget {
  final WidgetSettings? settings;
  final Future<void> Function(WidgetSettings next)? onChanged;

  const WidgetThemeSection({super.key, this.settings, this.onChanged});

  @override
  State<WidgetThemeSection> createState() => _WidgetThemeSectionState();
}

class _WidgetThemeSectionState extends State<WidgetThemeSection> {
  WidgetSettingsRepository? _repo;
  WidgetSettings _settings = const WidgetSettings();

  WidgetSettings get _effectiveSettings => widget.settings ?? _settings;

  @override
  void initState() {
    super.initState();
    if (widget.settings == null) {
      _load();
    }
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final repo = WidgetSettingsRepository(prefs);
    if (!mounted) return;
    setState(() {
      _repo = repo;
      _settings = repo.load();
    });
  }

  Future<void> _update(WidgetSettings next) async {
    if (widget.onChanged != null) {
      await widget.onChanged!(next);
      return;
    }
    setState(() => _settings = next);
    await _repo?.save(next);
    await WidgetService.instance.applyWidgetSettings(next);
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final current = _effectiveSettings;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 4),
          child: Text(
            'Widget Appearance',
            style: theme.textTheme.titleSmall?.copyWith(
              color: theme.colorScheme.primary,
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
        SwitchListTile(
          secondary: const Icon(Icons.palette_outlined),
          title: const Text('Match App Theme'),
          subtitle: const Text(
            'Use the same color palette and light/dark mode as the app',
          ),
          value: current.widgetFollowAppTheme,
          onChanged: (v) => _update(current.copyWith(widgetFollowAppTheme: v)),
        ),
        if (!current.widgetFollowAppTheme) ...[
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: AppThemeType.values
                  .where(
                    (t) =>
                        t != AppThemeType.dynamic ||
                        ThemeController.instance.isDynamicSupported,
                  )
                  .map((t) {
                    final selected = current.widgetThemeType == t.name;
                    return ChoiceChip(
                      avatar: t == AppThemeType.custom
                          ? CircleAvatar(
                              backgroundColor: Color(current.widgetCustomColor),
                            )
                          : null,
                      label: Text(t.label),
                      selected: selected,
                      onSelected: (_) async {
                        if (t == AppThemeType.custom) {
                          final picked = await showColorPicker(
                            context,
                            color: Color(current.widgetCustomColor),
                          );
                          if (picked != null) {
                            await _update(
                              current.copyWith(
                                widgetThemeType: t.name,
                                widgetCustomColor: picked.toARGB32(),
                              ),
                            );
                          }
                          return;
                        }
                        await _update(
                          current.copyWith(widgetThemeType: t.name),
                        );
                      },
                    );
                  })
                  .toList(),
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<String>(
                segments: const [
                  ButtonSegment(value: 'system', label: Text('System')),
                  ButtonSegment(value: 'light', label: Text('Light')),
                  ButtonSegment(value: 'dark', label: Text('Dark')),
                ],
                selected: {current.widgetThemeMode},
                onSelectionChanged: (sel) {
                  if (sel.isNotEmpty) {
                    _update(current.copyWith(widgetThemeMode: sel.first));
                  }
                },
              ),
            ),
          ),
        ],
      ],
    );
  }
}
