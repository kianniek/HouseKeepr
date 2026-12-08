import 'package:flutter/material.dart';

class WeatherErrorContent extends StatelessWidget {
  final VoidCallback onRetry;

  const WeatherErrorContent({super.key, required this.onRetry});

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          const Text('Unable to load weather'),
          TextButton(onPressed: onRetry, child: const Text('Retry')),
        ],
      ),
    );
  }
}
