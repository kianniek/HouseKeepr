import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:health_keepr/health_keepr.dart';

import '../models/health_connect_models.dart';
import '../state/open_gym_controller.dart';
import 'health_connect_settings_screen.dart';
import 'server_connect_screen.dart';
import 'settings/about_updates_settings_page.dart';
import 'settings/data_backup_settings_page.dart';
import 'settings/equipment_settings_page.dart';
import 'settings/fine_tuning_settings_page.dart';
import 'settings/live_widget_settings_page.dart';
import 'settings/look_home_settings_page.dart';
import 'settings/modules_settings_page.dart';
import 'settings/plan_schedule_settings_page.dart';
import 'settings/timer_alerts_settings_page.dart';
import 'settings/units_language_settings_page.dart';
import 'settings/workout_settings_page.dart';
import 'tools_screen.dart';

/// Categorized Settings hub for OpenGym with instant settings search,
/// modular sub-pages, HealthKeepr integrations, and v1.4.7 footer.
class OpenGymSettingsScreen extends StatefulWidget {
  const OpenGymSettingsScreen({super.key, required this.controller});

  final OpenGymController controller;

  @override
  State<OpenGymSettingsScreen> createState() => _OpenGymSettingsScreenState();
}

class _OpenGymSettingsScreenState extends State<OpenGymSettingsScreen> {
  final TextEditingController _searchCtrl = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchCtrl.dispose();
    super.dispose();
  }

  void _push(Widget page) {
    Navigator.of(
      context,
    ).push<void>(MaterialPageRoute<void>(builder: (_) => page));
  }

  List<_SearchEntry> _buildSearchIndex() {
    final c = widget.controller;
    return <_SearchEntry>[
      _SearchEntry(
        title: 'Workout',
        category: 'Training & Workout',
        keywords:
            'rest timer warmups effort rir rpe trophies layout cards list compact focus collapse skip screen awake animations',
        icon: Icons.fitness_center_outlined,
        onTap: () => _push(WorkoutSettingsPage(controller: c)),
      ),
      _SearchEntry(
        title: 'Fine-tuning',
        category: 'Training & Workout',
        keywords:
            'default progression deload weeks suggest deload timed holds workout buttons',
        icon: Icons.tune_outlined,
        onTap: () => _push(FineTuningSettingsPage(controller: c)),
      ),
      _SearchEntry(
        title: 'Timer alerts',
        category: 'Training & Workout',
        keywords:
            'sound rest end chime pr celebration vibrate haptics flash screen',
        icon: Icons.notifications_active_outlined,
        onTap: () => _push(TimerAlertsSettingsPage(controller: c)),
      ),
      _SearchEntry(
        title: 'Plan & schedule',
        category: 'Training & Workout',
        keywords:
            'how you train fixed week rotation week starts on monday sunday saturday weekly sets per muscle mev mrv starter plan',
        icon: Icons.calendar_today_outlined,
        onTap: () => _push(PlanScheduleSettingsPage(controller: c)),
      ),
      _SearchEntry(
        title: 'Equipment',
        category: 'Training & Workout',
        keywords:
            'plates dumbbells bars resistance bands bench equipment profile',
        icon: Icons.hardware_outlined,
        onTap: () => _push(EquipmentSettingsPage(controller: c)),
      ),
      _SearchEntry(
        title: 'Live widget',
        category: 'Training & Workout',
        keywords:
            'lock screen notification clean detailed android live update status chip',
        icon: Icons.widgets_outlined,
        onTap: () => _push(LiveWidgetSettingsPage(controller: c)),
      ),
      _SearchEntry(
        title: 'Units & language',
        category: 'Personalization & Modules',
        keywords:
            'weight unit kg lb decimals 0.5 0.25 speed km/h mph 1rm formula warmups volume bodyweight about you sex birth year weigh-in',
        icon: Icons.straighten_outlined,
        onTap: () => _push(UnitsLanguageSettingsPage(controller: c)),
      ),
      _SearchEntry(
        title: 'Look & Home',
        category: 'Personalization & Modules',
        keywords:
            'streak freezes sick travel weeks motion body diagram exercise drawings male female on home',
        icon: Icons.palette_outlined,
        onTap: () => _push(LookHomeSettingsPage(controller: c)),
      ),
      _SearchEntry(
        title: 'Modules',
        category: 'Personalization & Modules',
        keywords:
            'features switches start from everything skill ladders plate calculator structural balance fatigue recovery',
        icon: Icons.extension_outlined,
        onTap: () => _push(ModulesSettingsPage(controller: c)),
      ),
      _SearchEntry(
        title: 'Android Health Connect',
        category: 'Integrations & Tools',
        keywords: 'health connect sync calories heart rate workouts',
        icon: Icons.health_and_safety_outlined,
        onTap: () => _push(HealthConnectSettingsScreen(controller: c)),
      ),
      _SearchEntry(
        title: 'Connect to Server',
        category: 'Integrations & Tools',
        keywords: 'self-hosted server sync cloudflare access',
        icon: Icons.cloud_outlined,
        onTap: () => _push(ServerConnectScreen(controller: c)),
      ),
      _SearchEntry(
        title: 'Gym Tools',
        category: 'Integrations & Tools',
        keywords: 'plate loader 1rm estimator dots bmi ffmi calculator',
        icon: Icons.calculate_outlined,
        onTap: () => _push(ToolsScreen(controller: c)),
      ),
      _SearchEntry(
        title: 'Data & backup',
        category: 'Data & About',
        keywords:
            'json export import backup restore pdf performance report csv spreadsheet hevy webdav delete workouts reset everything',
        icon: Icons.storage_outlined,
        onTap: () => _push(DataBackupSettingsPage(controller: c)),
      ),
      _SearchEntry(
        title: 'About & updates',
        category: 'Data & About',
        keywords: 'version v1.4.7 whats new support opengym agpl v3 notice',
        icon: Icons.info_outline,
        onTap: () => _push(const AboutUpdatesSettingsPage()),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.controller;
    return AnimatedBuilder(
      animation: c,
      builder: (context, _) {
        final prefs = c.preferences;
        final conn = c.serverConnection;
        final q = _query.trim().toLowerCase();

        final searchResults = q.isEmpty
            ? const <_SearchEntry>[]
            : _buildSearchIndex()
                  .where(
                    (e) =>
                        e.title.toLowerCase().contains(q) ||
                        e.category.toLowerCase().contains(q) ||
                        e.keywords.toLowerCase().contains(q),
                  )
                  .toList();

        return Scaffold(
          appBar: AppBar(
            title: const Text('${OpenGymStrings.moduleName} Settings'),
          ),
          body: ListView(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 8),
                child: TextField(
                  controller: _searchCtrl,
                  onChanged: (v) => setState(() => _query = v),
                  decoration: InputDecoration(
                    hintText: 'Search settings',
                    prefixIcon: const Icon(Icons.search),
                    suffixIcon: _query.isNotEmpty
                        ? IconButton(
                            tooltip: 'Clear search',
                            icon: const Icon(Icons.clear),
                            onPressed: () {
                              _searchCtrl.clear();
                              setState(() => _query = '');
                            },
                          )
                        : null,
                    border: const OutlineInputBorder(),
                    isDense: true,
                  ),
                ),
              ),
              if (q.isNotEmpty) ...<Widget>[
                if (searchResults.isEmpty)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: Text('No matching settings found.')),
                  )
                else
                  for (final item in searchResults)
                    ListTile(
                      leading: Icon(item.icon),
                      title: Text(item.title),
                      subtitle: Text(item.category),
                      trailing: const Icon(Icons.chevron_right),
                      onTap: item.onTap,
                    ),
              ] else ...<Widget>[
                const _CategoryHeader('Training & Workout'),
                ListTile(
                  leading: const Icon(Icons.fitness_center_outlined),
                  title: const Text('Workout'),
                  subtitle: Text(
                    'Rest ${prefs.defaultRestSeconds}s • '
                    '${prefs.effortMode.toUpperCase()} • '
                    '${prefs.workoutLayout}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(WorkoutSettingsPage(controller: c)),
                ),
                ListTile(
                  leading: const Icon(Icons.tune_outlined),
                  title: const Text('Fine-tuning'),
                  subtitle: Text(
                    prefs.deloadWeeks > 0
                        ? 'Deload every ${prefs.deloadWeeks} weeks'
                        : 'Progression, deloads & timed holds',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(FineTuningSettingsPage(controller: c)),
                ),
                ListTile(
                  leading: const Icon(Icons.notifications_active_outlined),
                  title: const Text('Timer alerts'),
                  subtitle: Text(
                    '${prefs.soundEnabled ? 'Sound on' : 'Sound muted'} • '
                    '${prefs.hapticsEnabled ? 'Vibrate on' : 'Vibrate off'}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(TimerAlertsSettingsPage(controller: c)),
                ),
                ListTile(
                  leading: const Icon(Icons.calendar_today_outlined),
                  title: const Text('Plan & schedule'),
                  subtitle: Text(
                    '${prefs.trainingMode == 'rotation' ? 'Rotation' : 'Fixed Week'} • '
                    '13 muscle MEV–MRV targets',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(PlanScheduleSettingsPage(controller: c)),
                ),
                ListTile(
                  leading: const Icon(Icons.hardware_outlined),
                  title: const Text('Equipment'),
                  subtitle: Text(
                    'Bar ${prefs.barWeightKg} ${prefs.weightUnit} • '
                    '${prefs.ownedPlates.length} plates',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(EquipmentSettingsPage(controller: c)),
                ),
                ListTile(
                  leading: const Icon(Icons.widgets_outlined),
                  title: const Text('Live widget'),
                  subtitle: const Text(
                    'Lock screen & notification workout status preview',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(LiveWidgetSettingsPage(controller: c)),
                ),
                const Divider(),
                const _CategoryHeader('Personalization & Modules'),
                ListTile(
                  leading: const Icon(Icons.straighten_outlined),
                  title: const Text('Units & language'),
                  subtitle: Text(
                    '${prefs.weightUnit} • ${prefs.speedUnit} • '
                    '${prefs.oneRmFormula.toUpperCase()}',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(UnitsLanguageSettingsPage(controller: c)),
                ),
                ListTile(
                  leading: const Icon(Icons.palette_outlined),
                  title: const Text('Look & Home'),
                  subtitle: const Text(
                    'Streak freezes, sick/travel weeks, body diagram & Home cards',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(LookHomeSettingsPage(controller: c)),
                ),
                ListTile(
                  leading: const Icon(Icons.extension_outlined),
                  title: const Text('Modules'),
                  subtitle: Text(
                    '${prefs.modules.values.where((v) => v).length} of '
                    '${prefs.modules.length} modules enabled',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(ModulesSettingsPage(controller: c)),
                ),
                const Divider(),
                const _CategoryHeader('Integrations & Tools'),
                ListTile(
                  leading: Icon(
                    c.healthConnectSettings.enabled &&
                            c.healthConnectSdkStatus ==
                                HealthConnectSdkStatus.available
                        ? Icons.favorite_rounded
                        : Icons.health_and_safety_outlined,
                  ),
                  title: const Text('Android Health Connect'),
                  subtitle: Text(
                    c.healthConnectSdkStatus ==
                            HealthConnectSdkStatus.unavailable
                        ? 'Unavailable on this device'
                        : c.healthConnectSettings.enabled
                        ? 'Connected (workouts, body metrics, calories & HR)'
                        : 'Off (tap to configure)',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () =>
                      _push(HealthConnectSettingsScreen(controller: c)),
                ),
                ListTile(
                  leading: Icon(
                    conn != null && conn.isConnected
                        ? Icons.cloud_done_outlined
                        : Icons.cloud_off_outlined,
                  ),
                  title: const Text('Connect to Server'),
                  subtitle: Text(
                    conn != null && conn.isConnected
                        ? 'Connected: ${conn.serverUrl}'
                        : 'Offline (Local device storage only)',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(ServerConnectScreen(controller: c)),
                ),
                ListTile(
                  leading: const Icon(Icons.calculate_outlined),
                  title: const Text('Gym Tools'),
                  subtitle: const Text(
                    'Plate Loader, 1RM, DOTS, BMI & FFMI calculators',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(ToolsScreen(controller: c)),
                ),
                const _PinOpenGymTile(),
                const Divider(),
                const _CategoryHeader('Data & About'),
                ListTile(
                  leading: const Icon(Icons.storage_outlined),
                  title: const Text('Data & backup'),
                  subtitle: const Text(
                    'JSON, PDF report, CSV, Hevy import, WebDAV & reset',
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(DataBackupSettingsPage(controller: c)),
                ),
                ListTile(
                  leading: const Icon(Icons.info_outline),
                  title: const Text('About & updates'),
                  subtitle: const Text(
                    '${AboutUpdatesSettingsPage.appVersion} • '
                    "What's new, Support & AGPL v3",
                  ),
                  trailing: const Icon(Icons.chevron_right),
                  onTap: () => _push(const AboutUpdatesSettingsPage()),
                ),
              ],
              const SizedBox(height: 20),
              Center(
                child: Padding(
                  padding: const EdgeInsets.only(bottom: 24),
                  child: Text(
                    '${OpenGymStrings.moduleName} ${AboutUpdatesSettingsPage.appVersion}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                      color: Theme.of(context).colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _CategoryHeader extends StatelessWidget {
  const _CategoryHeader(this.title);
  final String title;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 4),
      child: Text(
        title,
        style: Theme.of(context).textTheme.labelLarge?.copyWith(
          color: Theme.of(context).colorScheme.primary,
        ),
      ),
    );
  }
}

class _SearchEntry {
  const _SearchEntry({
    required this.title,
    required this.category,
    required this.keywords,
    required this.icon,
    required this.onTap,
  });

  final String title;
  final String category;
  final String keywords;
  final IconData icon;
  final VoidCallback onTap;
}

class _PinOpenGymTile extends StatefulWidget {
  const _PinOpenGymTile();

  @override
  State<_PinOpenGymTile> createState() => _PinOpenGymTileState();
}

class _PinOpenGymTileState extends State<_PinOpenGymTile> {
  static const MethodChannel _shortcutsChannel = MethodChannel(
    'housekeepr/shortcuts',
  );
  bool _supported = false;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final supported =
          await _shortcutsChannel.invokeMethod<bool>('canPinShortcuts') ??
          false;
      if (mounted && supported) {
        setState(() => _supported = true);
      }
    } catch (_) {}
  }

  @override
  Widget build(BuildContext context) {
    if (!_supported) return const SizedBox.shrink();
    return ListTile(
      leading: const Icon(Icons.add_to_home_screen_outlined),
      title: const Text('Pin ${OpenGymStrings.moduleName} to Home Screen'),
      subtitle: const Text(
        'Add a direct ${OpenGymStrings.moduleName} icon to your launcher',
      ),
      onTap: () async {
        try {
          await _shortcutsChannel.invokeMethod<bool>('pinShortcut', {
            'id': 'open_gym',
            'shortLabel': OpenGymStrings.moduleName,
            'longLabel': 'Open ${OpenGymStrings.moduleName}',
            'uri': 'housekeepr://opengym',
            'iconKey': 'open_gym',
          });
        } catch (_) {}
      },
    );
  }
}
