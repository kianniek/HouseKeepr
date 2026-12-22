import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../../core/extensions.dart';
import '../../../../../services/weather_service.dart';
import '../../../../../services/widget_service.dart';
import 'stable_loading_card.dart';
import 'weather/weather_error_content.dart';
import 'weather/weather_location_picker_sheet.dart';
import 'weather/weather_upcoming_forecast_card.dart';

class ScheduledForecast {
  final TimeOfDay time;
  final HourlyForecast forecast;

  const ScheduledForecast({required this.time, required this.forecast});
}

class WeatherSelection {
  final WeatherLocation location;
  final List<TimeOfDay> targetTimes;
  final bool showMultipleForecasts;

  const WeatherSelection({
    required this.location,
    required this.targetTimes,
    required this.showMultipleForecasts,
  });
}

List<ScheduledForecast> findUpcomingForecasts(
  DateTime now,
  List<TimeOfDay> targetTimes,
  List<HourlyForecast> hourly,
) {
  final candidates = targetTimes.map((time) {
    var target = DateTime(now.year, now.month, now.day, time.hour, time.minute);
    if (!target.isAfter(now)) {
      target = target.add(const Duration(days: 1));
    }
    return (time: time, target: target);
  }).toList()..sort((a, b) => a.target.compareTo(b.target));

  final upcoming = <ScheduledForecast>[];
  for (final candidate in candidates) {
    if (candidate.target.isAfter(now.add(const Duration(hours: 24)))) {
      break;
    }
    final forecast = hourly.cast<HourlyForecast?>().firstWhere(
      (entry) =>
          entry!.time.year == candidate.target.year &&
          entry.time.month == candidate.target.month &&
          entry.time.day == candidate.target.day &&
          entry.time.hour == candidate.target.hour,
      orElse: () => null,
    );
    if (forecast != null) {
      upcoming.add(ScheduledForecast(time: candidate.time, forecast: forecast));
    }
    if (upcoming.length == 3) break;
  }
  return upcoming;
}

ScheduledForecast? findUpcomingForecast(
  DateTime now,
  List<TimeOfDay> targetTimes,
  List<HourlyForecast> hourly,
) {
  final upcoming = findUpcomingForecasts(now, targetTimes, hourly);
  return upcoming.isEmpty ? null : upcoming.first;
}

List<ScheduledForecast> forecastsForDisplay(
  List<ScheduledForecast> upcoming, {
  required bool showMultiple,
}) {
  return showMultiple ? upcoming : upcoming.take(1).toList();
}

class WeatherCard extends StatefulWidget {
  final WeatherService? weatherService;

  const WeatherCard({super.key, this.weatherService});

  @override
  State<WeatherCard> createState() => _WeatherCardState();
}

class _WeatherCardState extends State<WeatherCard> {
  static const String _locationKey = 'weather_card_location_v1';
  static const String _targetTimesKey = 'weather_card_target_times_v1';
  static const String _showMultipleForecastsKey =
      'weather_card_show_multiple_v1';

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
  WeatherForecast? _forecast;
  Object? _error;
  bool _loading = true;
  bool _showMultipleForecasts = true;
  bool _hasUserEdited = false;

  @override
  void initState() {
    super.initState();
    _weatherService = widget.weatherService ?? WeatherService();
    _initialize();
  }

  Future<void> _initialize() async {
    await _loadPreferences();
    if (!mounted) return;
    await _loadForecast();
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted || _hasUserEdited) return;

    WeatherLocation? savedLocation;
    final rawLocation = prefs.getString(_locationKey);
    if (rawLocation != null) {
      try {
        final decoded = jsonDecode(rawLocation);
        if (decoded is Map<String, dynamic>) {
          savedLocation = WeatherLocation.fromJson(decoded);
        }
      } catch (_) {}
    }

    List<TimeOfDay>? savedTimes;
    final rawTimes = prefs.getStringList(_targetTimesKey);
    if (rawTimes != null && rawTimes.isNotEmpty) {
      final parsed = rawTimes
          .map(_parseTimeOfDay)
          .whereType<TimeOfDay>()
          .toList();
      if (parsed.isNotEmpty) {
        savedTimes = parsed;
      }
    }

    final savedShowMultiple = prefs.getBool(_showMultipleForecastsKey);

    if (savedLocation == null &&
        savedTimes == null &&
        savedShowMultiple == null) {
      return;
    }

    setState(() {
      if (savedLocation != null) _location = savedLocation;
      if (savedTimes != null) _targetTimes = savedTimes;
      if (savedShowMultiple != null) _showMultipleForecasts = savedShowMultiple;
    });
  }

  Future<void> _savePreferences(WeatherSelection selection) async {
    final prefs = await SharedPreferences.getInstance();
    await Future.wait([
      prefs.setString(_locationKey, jsonEncode(selection.location.toJson())),
      prefs.setStringList(
        _targetTimesKey,
        selection.targetTimes.map(_formatTimeOfDay).toList(),
      ),
      prefs.setBool(_showMultipleForecastsKey, selection.showMultipleForecasts),
    ]);
  }

  static String _formatTimeOfDay(TimeOfDay time) =>
      '${time.hour.toString().padLeft(2, '0')}:${time.minute.toString().padLeft(2, '0')}';

  static TimeOfDay? _parseTimeOfDay(String raw) {
    final parts = raw.split(':');
    if (parts.length != 2) return null;
    final hour = int.tryParse(parts[0]);
    final minute = int.tryParse(parts[1]);
    if (hour == null || minute == null) return null;
    if (hour < 0 || hour > 23 || minute < 0 || minute > 59) return null;
    return TimeOfDay(hour: hour, minute: minute);
  }

  @override
  void dispose() {
    if (widget.weatherService == null) _weatherService.dispose();
    super.dispose();
  }

  Future<void> _loadForecast() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final forecast = await _weatherService.fetchForecast(_location);
      if (!mounted) return;
      setState(() {
        _forecast = forecast;
        _loading = false;
      });
      unawaited(
        WidgetService.instance.updateWeatherWidget(
          location: _location,
          forecast: forecast,
          useFahrenheit: isSystemFahrenheit(context),
        ),
      );
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _error = error;
        _loading = false;
      });
    }
  }

  Future<void> _openLocationPicker() async {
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
      _hasUserEdited = true;
      _location = selection.location;
      _targetTimes = selection.targetTimes;
      _showMultipleForecasts = selection.showMultipleForecasts;
    });
    await _savePreferences(selection);
    await _loadForecast();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;
    final condition = _forecast == null
        ? null
        : WeatherCondition.fromCode(_forecast!.currentWeatherCode);
    final upcoming = _forecast == null
        ? const <ScheduledForecast>[]
        : forecastsForDisplay(
            findUpcomingForecasts(
              DateTime.now(),
              _targetTimes,
              _forecast!.hourly,
            ),
            showMultiple: _showMultipleForecasts,
          );

    return StableLoadingCard(
      storageKey: 'dashboard_card_height_weather_v1',
      isLoading: _loading,
      onTap: _openLocationPicker,
      child: _loading
          ? const Center(child: CircularProgressIndicator())
          : _error != null
          ? WeatherErrorContent(onRetry: _loadForecast)
          : Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'Weather',
                      style: textTheme.titleSmall?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    Text(
                      condition?.icon ?? '🌡️',
                      style: const TextStyle(fontSize: 24),
                    ),
                  ],
                ),
                const SizedBox(height: 12),
                Text(
                  formatTemperature(_forecast!.currentTemperature, context),
                  style: textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                  ),
                ),
                Text(
                  _location.displayName,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  condition!.label,
                  style: textTheme.bodySmall?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontStyle: FontStyle.italic,
                  ),
                ),
                if (upcoming.isNotEmpty) ...[
                  const SizedBox(height: 10),
                  WeatherUpcomingForecastCard(upcoming: upcoming),
                ],
              ],
            ),
    );
  }
}
