import 'package:flutter/material.dart';

import '../../../../../../core/extensions.dart';
import '../../../../../../services/weather_service.dart';
import '../weather_card.dart' show ScheduledForecast;

class WeatherUpcomingForecastCard extends StatelessWidget {
  final List<ScheduledForecast> upcoming;

  const WeatherUpcomingForecastCard({super.key, required this.upcoming});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
      decoration: BoxDecoration(
        color: scheme.surface.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Column(
        children: [
          for (var index = 0; index < upcoming.length; index++) ...[
            if (index > 0)
              Divider(
                height: 1,
                color: scheme.outlineVariant.withValues(alpha: 0.35),
              ),
            WeatherUpcomingForecastRow(forecast: upcoming[index]),
          ],
        ],
      ),
    );
  }
}

class WeatherUpcomingForecastRow extends StatelessWidget {
  final ScheduledForecast forecast;

  const WeatherUpcomingForecastRow({super.key, required this.forecast});

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final condition = WeatherCondition.fromCode(forecast.forecast.weatherCode);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Icon(Icons.schedule, size: 12, color: scheme.onSurfaceVariant),
          const SizedBox(width: 4),
          Expanded(
            child: Text(
              formatTimeWithSystemDefault(forecast.time, context),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(color: scheme.onSurfaceVariant, fontSize: 11),
            ),
          ),
          const SizedBox(width: 4),
          Text(condition.icon, style: const TextStyle(fontSize: 14)),
          const SizedBox(width: 3),
          Text(
            formatTemperature(forecast.forecast.temperature, context),
            style: TextStyle(
              color: scheme.onSurfaceVariant,
              fontSize: 11,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
