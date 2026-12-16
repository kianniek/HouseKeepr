import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../../core/widget_settings.dart';
import '../../../../../services/widget_service.dart';
import 'widget_theme_section.dart';

typedef WidgetSettingsBuilder =
    List<Widget> Function(
      BuildContext context,
      WidgetSettings settings,
      Future<void> Function(WidgetSettings next) updateSettings,
    );

class SingleWidgetSettingsScaffold extends StatefulWidget {
  final String title;
  final int? appWidgetId;
  final WidgetSettingsBuilder builder;

  const SingleWidgetSettingsScaffold({
    super.key,
    required this.title,
    this.appWidgetId,
    required this.builder,
  });

  @override
  State<SingleWidgetSettingsScaffold> createState() =>
      _SingleWidgetSettingsScaffoldState();
}

class _SingleWidgetSettingsScaffoldState
    extends State<SingleWidgetSettingsScaffold> {
  static const _widgetActionsChannel = MethodChannel(
    'housekeepr/widget_actions',
  );

  WidgetSettingsRepository? _repository;
  WidgetSettings _settings = const WidgetSettings();
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final repo = WidgetSettingsRepository(prefs);
    if (!mounted) return;
    setState(() {
      _repository = repo;
      _settings = repo.load();
      _loading = false;
    });
  }

  Future<void> _updateSettings(WidgetSettings next) async {
    setState(() => _settings = next);
    await _repository?.save(next);
    await WidgetService.instance.applyWidgetSettings(next);
  }

  Future<void> _saveAndFinish() async {
    if (_saving) return;
    setState(() => _saving = true);
    try {
      await _repository?.save(_settings);
      await WidgetService.instance.applyWidgetSettings(_settings);
      if (widget.appWidgetId != null) {
        try {
          await _widgetActionsChannel.invokeMethod(
            'finishWidgetConfiguration',
            {'appWidgetId': widget.appWidgetId},
          );
        } catch (_) {}
      }
      if (mounted) {
        Navigator.of(context).maybePop();
      }
    } finally {
      if (mounted) {
        setState(() => _saving = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isWidgetConfig = widget.appWidgetId != null;

    return Scaffold(
      appBar: AppBar(
        title: Text(widget.title),
        actions: [
          if (isWidgetConfig)
            TextButton(
              onPressed: _loading || _saving ? null : _saveAndFinish,
              child: const Text('Save'),
            ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                ...widget.builder(context, _settings, _updateSettings),
                const Divider(height: 1),
                WidgetThemeSection(
                  settings: _settings,
                  onChanged: _updateSettings,
                ),
              ],
            ),
      bottomNavigationBar: isWidgetConfig && !_loading
          ? SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: FilledButton.icon(
                  onPressed: _saving ? null : _saveAndFinish,
                  icon: const Icon(Icons.check),
                  label: const Text('Save & Return Home'),
                ),
              ),
            )
          : null,
    );
  }
}
