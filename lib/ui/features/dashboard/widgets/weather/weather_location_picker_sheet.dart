import 'dart:async';

import 'package:flutter/material.dart';
import 'package:geolocator/geolocator.dart';

import '../../../../../../core/extensions.dart';
import '../../../../../../generated/app_localizations.dart';
import '../../../../../../services/weather_service.dart';
import '../../../../common/widgets/keyboard_inset_padding.dart';
import '../weather_card.dart' show WeatherSelection;

class WeatherLocationPickerSheet extends StatefulWidget {
  final WeatherService weatherService;
  final WeatherLocation initialLocation;
  final List<TimeOfDay> initialTimes;
  final bool initialShowMultipleForecasts;

  const WeatherLocationPickerSheet({
    super.key,
    required this.weatherService,
    required this.initialLocation,
    required this.initialTimes,
    required this.initialShowMultipleForecasts,
  });

  @override
  State<WeatherLocationPickerSheet> createState() =>
      _WeatherLocationPickerSheetState();
}

class _WeatherLocationPickerSheetState
    extends State<WeatherLocationPickerSheet> {
  late final TextEditingController _searchController;
  Timer? _debounce;
  List<WeatherLocation> _suggestions = [];
  late WeatherLocation _location;
  late List<TimeOfDay> _times;
  late bool _showMultipleForecasts;
  bool _searching = false;
  String? _error;
  int _searchSeq = 0;

  @override
  void initState() {
    super.initState();
    _searchController = TextEditingController();
    _location = widget.initialLocation;
    _times = [...widget.initialTimes];
    _showMultipleForecasts = widget.initialShowMultipleForecasts;
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _search(String query) {
    _debounce?.cancel();
    final seq = ++_searchSeq;
    if (query.trim().isEmpty) {
      setState(() {
        _suggestions = [];
        _searching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () async {
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _searching = true;
        _error = null;
      });
      try {
        final suggestions = await widget.weatherService.searchLocations(query);
        if (!mounted || seq != _searchSeq) return;
        setState(() {
          _suggestions = suggestions;
          _searching = false;
        });
      } catch (error) {
        if (!mounted || seq != _searchSeq) return;
        setState(() {
          _searching = false;
          _error = error.toString();
        });
      }
    });
  }

  Future<void> _useCurrentLocation() async {
    setState(() => _error = null);
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        throw const LocationServiceDisabledException();
      }
      var permission = await Geolocator.checkPermission();
      if (permission == LocationPermission.denied) {
        permission = await Geolocator.requestPermission();
      }
      if (permission == LocationPermission.denied) {
        throw const PermissionDeniedException(
          'Location permission was denied.',
        );
      }
      if (permission == LocationPermission.deniedForever) {
        throw const PermissionDeniedException(
          'Location permission is permanently denied. Enable it in system settings.',
        );
      }
      final position = await Geolocator.getCurrentPosition();
      if (!mounted) return;
      setState(() {
        _location = WeatherLocation(
          name: 'Current location',
          latitude: position.latitude,
          longitude: position.longitude,
        );
        _searchController.clear();
        _suggestions = [];
      });
    } catch (error) {
      if (!mounted) return;
      setState(() => _error = _locationError(error));
    }
  }

  String _locationError(Object error) {
    if (error is LocationServiceDisabledException) {
      return 'Location services are disabled. Enable them and try again.';
    }
    if (error is PermissionDeniedException) {
      return error.message ?? 'Location permission was denied.';
    }
    return 'Could not determine your current location.';
  }

  Future<void> _addTime() async {
    final picked = await showTimePicker(
      context: context,
      initialTime: TimeOfDay.now(),
    );
    if (picked == null || !mounted) return;
    if (_times.any(
      (time) => time.hour == picked.hour && time.minute == picked.minute,
    )) {
      return;
    }
    setState(() => _times = [..._times, picked]..sort(_compareTimes));
  }

  int _compareTimes(TimeOfDay a, TimeOfDay b) =>
      (a.hour * 60 + a.minute).compareTo(b.hour * 60 + b.minute);

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: KeyboardInsetPadding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 20),
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 650),
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Center(
                  child: Container(
                    width: 36,
                    height: 4,
                    decoration: BoxDecoration(
                      color: Theme.of(context).colorScheme.outline,
                      borderRadius: BorderRadius.circular(4),
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Text(
                  'Weather location',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _searchController,
                  onChanged: _search,
                  decoration: InputDecoration(
                    labelText: AppLocalizations.of(context).searchForCity,
                    prefixIcon: const Icon(Icons.search),
                    border: const OutlineInputBorder(),
                  ),
                ),
                if (_searching)
                  const Padding(
                    padding: EdgeInsets.all(12),
                    child: LinearProgressIndicator(),
                  ),
                ..._suggestions.map(
                  (location) => ListTile(
                    contentPadding: EdgeInsets.zero,
                    leading: const Icon(Icons.location_city),
                    title: Text(location.displayName),
                    onTap: () => setState(() {
                      _location = location;
                      _searchController.text = location.displayName;
                      _suggestions = [];
                    }),
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _useCurrentLocation,
                  icon: const Icon(Icons.my_location),
                  label: Text(AppLocalizations.of(context).useCurrentLocation),
                ),
                const SizedBox(height: 12),
                Text(
                  AppLocalizations.of(context).forecastTimes,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  title: Text(
                    AppLocalizations.of(context).showMultipleUpcomingTimes,
                  ),
                  subtitle: Text(
                    AppLocalizations.of(
                      context,
                    ).showMultipleUpcomingTimesSubtitle,
                  ),
                  value: _showMultipleForecasts,
                  onChanged: (value) =>
                      setState(() => _showMultipleForecasts = value),
                ),
                const SizedBox(height: 4),
                if (_times.isEmpty)
                  Text(AppLocalizations.of(context).noTargetTimesSelected)
                else
                  Wrap(
                    spacing: 8,
                    runSpacing: 4,
                    children: _times
                        .map(
                          (time) => InputChip(
                            label: Text(
                              formatTimeWithSystemDefault(time, context),
                            ),
                            selected: true,
                            onSelected: (_) => setState(
                              () => _times = _times
                                  .where(
                                    (item) =>
                                        item.hour != time.hour ||
                                        item.minute != time.minute,
                                  )
                                  .toList(),
                            ),
                            onDeleted: () => setState(
                              () => _times = _times
                                  .where(
                                    (item) =>
                                        item.hour != time.hour ||
                                        item.minute != time.minute,
                                  )
                                  .toList(),
                            ),
                          ),
                        )
                        .toList(),
                  ),
                TextButton.icon(
                  onPressed: _addTime,
                  icon: const Icon(Icons.add),
                  label: Text(AppLocalizations.of(context).addTime),
                ),
                if (_error != null)
                  Padding(
                    padding: const EdgeInsets.only(top: 8),
                    child: Text(
                      _error!,
                      style: TextStyle(
                        color: Theme.of(context).colorScheme.error,
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () => Navigator.pop(
                      context,
                      WeatherSelection(
                        location: _location,
                        targetTimes: _times,
                        showMultipleForecasts: _showMultipleForecasts,
                      ),
                    ),
                    child: Text(AppLocalizations.of(context).apply),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
