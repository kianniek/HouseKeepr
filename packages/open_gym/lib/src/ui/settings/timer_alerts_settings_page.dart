import 'package:flutter/material.dart';

import '../../audio/open_gym_sound_service.dart';
import '../../state/open_gym_controller.dart';

/// Timer alerts settings: sound toggle, rest-end chime + preview,
/// PR celebration sound, vibrate/haptics, and flash screen.
class TimerAlertsSettingsPage extends StatelessWidget {
  const TimerAlertsSettingsPage({super.key, required this.controller});

  final OpenGymController controller;

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final prefs = controller.preferences;
        final currentSound = OpenGymSoundService.restSounds.any(
          (s) => s.id == prefs.restSound,
        )
            ? prefs.restSound
            : 'chime';

        return Scaffold(
          appBar: AppBar(title: const Text('Timer alerts')),
          body: ListView(
            children: <Widget>[
              SwitchListTile(
                title: const Text('Play a sound'),
                subtitle: const Text(
                  'Set ticks, 3-2-1 countdown, and rest chimes',
                ),
                value: prefs.soundEnabled,
                onChanged: (v) =>
                    controller.savePreferences(prefs.copyWith(soundEnabled: v)),
              ),
              ListTile(
                title: const Text('Rest End Sound'),
                subtitle: Text(
                  OpenGymSoundService.profileFor(currentSound).label,
                ),
                trailing: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    IconButton(
                      tooltip: 'Preview sound',
                      icon: const Icon(Icons.volume_up_outlined),
                      onPressed: () => controller.soundService.playRestEndChime(
                        kind: currentSound,
                        soundEnabled: true,
                        hapticsEnabled: prefs.hapticsEnabled,
                      ),
                    ),
                    DropdownButton<String>(
                      value: currentSound,
                      items: OpenGymSoundService.restSounds
                          .map(
                            (s) => DropdownMenuItem<String>(
                              value: s.id,
                              child: Text(s.label),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) {
                          controller.savePreferences(
                            prefs.copyWith(restSound: v),
                          );
                          controller.soundService.playRestEndChime(
                            kind: v,
                            soundEnabled: prefs.soundEnabled,
                            hapticsEnabled: false,
                          );
                        }
                      },
                    ),
                  ],
                ),
              ),
              SwitchListTile(
                title: const Text('PR Celebration Sound'),
                subtitle: const Text(
                  'Play rising chime when a record is beaten',
                ),
                value: prefs.prSoundEnabled,
                onChanged: prefs.soundEnabled
                    ? (v) => controller.savePreferences(
                        prefs.copyWith(prSoundEnabled: v),
                      )
                    : null,
              ),
              const Divider(),
              SwitchListTile(
                title: const Text('Vibrate'),
                subtitle: const Text('Tactile feedback on sets and rest end'),
                value: prefs.hapticsEnabled,
                onChanged: (v) => controller.savePreferences(
                  prefs.copyWith(hapticsEnabled: v),
                ),
              ),
              SwitchListTile(
                title: const Text('Flash the screen'),
                subtitle: const Text(
                  'Briefly flash the workout screen when rest ends',
                ),
                value: prefs.flashScreen,
                onChanged: (v) =>
                    controller.savePreferences(prefs.copyWith(flashScreen: v)),
              ),
            ],
          ),
        );
      },
    );
  }
}
