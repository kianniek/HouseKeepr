import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../core/extensions.dart';
import '../../../../services/weather_service.dart';
import '../../../../services/widget_service.dart';
import '../../dashboard/widgets/weather/weather_location_picker_sheet.dart';
import '../../dashboard/widgets/weather_card.dart';

/// Settings screen for configuring the Android Weather home-screen widget.
/// Shares location preferences with the dashboard [WeatherCard].
class WeatherWidgetSettingsPage extends StatefulWidget {
  final int? appWidgetId;
  final WeatherService? weatherService;

  const WeatherWidgetSettingsPage({
    super.key,
    this.appWidgetId,
    this.weatherService,
  });

  @override
  State<WeatherWidgetSettingsPage> createState() =>
      _WeatherWidgetSettingsPageState();
}

class _WeatherWidgetSettingsPageState extends State<WeatherWidgetSettingsPage> {
  static const _channel = MethodChannel('housekeepr/widget_actions');
  static const _locationKey = 'weather_card_location_v1';
  static const _targetTimesKey = 'weather_card_target_times_v1';
  static const _showMultipleForecastsKey = 'weather_card_show_multiple_v1';

  late final WeatherService _weatherService;
  WeatherLocation _location = const WeatherLocation(
    name: 'Amsterdam',
    country: 'Netherlands',
    latitude: 52.3676,
    longitude: 4.9041,
  );
  List<TimeOfDay> _targetTimes = const [
    TimeOfDay(hour: 8, minute: 0),
    TimeOfDay(hour: 13, minute: 0),
    TimeOfDay(hour: 19, minute: 0),
  ];
  bool _showMultipleForecasts = true;
  bool _loading = true;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _weatherService = widget.weatherService ?? WeatherService();
    _load();
  }

  @override
  void dispose() {
    if (widget.weatherService == null) _weatherService.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    final prefs = await SharedPreferences.getInstance();
    final rawLocation = prefs.getString(_locationKey);
    if (rawLocation != null) {
      try {
        final decoded = jsonDecode(rawLocation);
        if (decoded is Map<String, dynamic>) {
          _location = WeatherLocation.fromJson(decoded);
        }
      } catch (_) {}
    }
    final rawTimes = prefs.getStringList(_targetTimesKey);
    if (rawTimes != null && rawTimes.isNotEmpty) {
      final parsed = rawTimes
          .map((raw) {
            final parts = raw.split(':');
            if (parts.length != 2) return null;
            final hour = int.tryParse(parts[0]);
            final minute = int.tryParse(parts[1]);
            if (hour == null || minute == null) return null;
            if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
            return TimeOfDay(hour: hour, minute: minute);
          })
          .whereType<TimeOfDay>()
          .toList();
      if (parsed.isNotEmpty) _targetTimes = parsed;
    }
    _showMultipleForecasts =
        prefs.getBool(_showMultipleForecastsKey) ?? _showMultipleForecasts;
    if (mounted) setState(() => _loading = false);
  }

  Future<void> _pickLocation() async {
    final selection = await showModalBottomSheet<WeatherSelection>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      builder: (_) => WeatherLocationPickerSheet(
        weatherService: _weatherService,
        initialLocation: _location,
        initialTimes: _targetTimes,
        initialShowMultipleForecasts: _showMultipleForecasts,
      ),
    );
    if (!mounted || selection == null) return;
    setState(() {
      _location = selection.location;
      _targetTimes = selection.targetTimes;
      _showMultipleForecasts = selection.showMultipleForecasts;
    });
  }

  Future<void> _save() async {
    setState(() => _saving = true);
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setString(_locationKey, jsonEncode(_location.toJson())),
      prefs.setStringList(
        _targetTimesKey,
        _targetTimes
            .map(
              (t) =>
                  '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}',
            )
            .toList(),
      ),
      prefs.setBool(_showMultipleForecastsKey, _showMultipleForecasts),
    ]);

    WeatherForecast? forecast;
    try {
      forecast = await _weatherService.fetchForecast(_location);
    } catch (_) {
      // Widget can still render cached/fetched location data.
    }

    if (!mounted) return;
    await WidgetService.instance.updateWeatherWidget(
      location: _location,
      forecast: forecast,
      useFahrenheit: isSystemFahrenheit(context),
    );

    if (widget.appWidgetId != null) {
      try {
        await _channel.invokeMethod('finishWidgetConfiguration', {
          'appWidgetId': widget.appWidgetId,
        });
      } catch (_) {}
      return;
    }

    if (!mounted) return;
    setState(() => _saving = false);
    Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Weather Widget')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : ListView(
              children: [
                ListTile(
                  leading: const Icon(Icons.near_me_outlined),
                  title: const Text('Location'),
                  subtitle: Text(_location.displayName),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: _pickLocation,
                ),
                const Divider(height: 1),
                const Padding(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'Resize the widget on your home screen to switch between 2×1, 2×2, 3×2, 4×1, 4×2, 4×3, and 4×4 layouts.',
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: FilledButton(
                    onPressed: _saving ? null : _save,
                    child: _saving
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Text('Save & Refresh Widget'),
                  ),
                ),
              ],
            ),
    );
  }
}
