import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:health_keepr/health_keepr.dart';

/// About & updates settings: version v1.4.7, release notes, support, and AGPL v3 / NOTICE.md.
class AboutUpdatesSettingsPage extends StatelessWidget {
  const AboutUpdatesSettingsPage({super.key});

  static const String appVersion = 'v1.4.7';

  static const List<String> _whatsNew = <String>[
    'Categorized Settings hub with instant search across all preferences',
    'Live Workout Widget customization & Android Live Updates support',
    'Fine-tuning: default progression policies, deload cadence & timed holds',
    '13-muscle weekly MEV–MRV volume range editor & starter plan loader',
    'Equipment manager with Plates, Dumbbells, Bars, Bands, Bench & Profiles',
    'Real file JSON backup/restore, PDF performance report, CSV & Hevy import',
  ];

  void _showWhatsNew(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text("What's new in $appVersion"),
        content: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: _whatsNew
                .map(
                  (item) => Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: <Widget>[
                        const Text('• '),
                        Expanded(child: Text(item)),
                      ],
                    ),
                  ),
                )
                .toList(),
          ),
        ),
        actions: <Widget>[
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showSupportDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Support ${OpenGymStrings.moduleName}'),
        content: const Text(
          '${OpenGymStrings.moduleName} is free, open-source software (AGPL v3). '
          'You can support development by starring the repository, reporting '
          'bugs, or sharing ${OpenGymStrings.moduleName} with training partners.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () async {
              await Clipboard.setData(
                const ClipboardData(text: 'https://github.com/opengym-app'),
              );
              if (ctx.mounted) Navigator.of(ctx).pop();
              if (context.mounted) {
                ScaffoldMessenger.of(context).showSnackBar(
                  const SnackBar(content: Text('Project link copied.')),
                );
              }
            },
            child: const Text('Copy Link'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  void _showLicenseDialog(BuildContext context) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('AGPL v3 / NOTICE.md'),
        content: const SingleChildScrollView(
          child: Text(
            '${OpenGymStrings.moduleName} Module for Health Keepr\n'
            'Licensed under the GNU Affero General Public License v3.0 (AGPL-3.0).\n\n'
            'Exercise catalog & body map SVG paths are included under their '
            'respective open-source notices in NOTICE.md. '
            'All workout data stays 100% local on your device unless you '
            'explicitly connect a self-hosted server or WebDAV endpoint.',
          ),
        ),
        actions: <Widget>[
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About & updates')),
      body: ListView(
        children: <Widget>[
          ListTile(
            leading: const Icon(Icons.info_outline),
            title: const Text(OpenGymStrings.moduleName),
            subtitle: const Text('Version $appVersion • 100% local-first'),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.new_releases_outlined),
            title: const Text("What's new in this version"),
            subtitle: const Text('Release highlights for $appVersion'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showWhatsNew(context),
          ),
          ListTile(
            leading: const Icon(Icons.favorite_outline),
            title: const Text('Support ${OpenGymStrings.moduleName}'),
            subtitle: const Text(
              'Contribute, star, or share ${OpenGymStrings.moduleName}',
            ),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showSupportDialog(context),
          ),
          ListTile(
            leading: const Icon(Icons.gavel_outlined),
            title: const Text('AGPL v3 / NOTICE.md'),
            subtitle: const Text('Open-source license and third-party notices'),
            trailing: const Icon(Icons.chevron_right),
            onTap: () => _showLicenseDialog(context),
          ),
        ],
      ),
    );
  }
}
