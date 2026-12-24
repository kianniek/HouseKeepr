import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../state/open_gym_controller.dart';

/// Data & backup settings: JSON file export/import, PDF performance report,
/// CSV export, CSV/XML app import, Hevy API import, WebDAV backup/restore,
/// and destructive data resets.
class DataBackupSettingsPage extends StatelessWidget {
  const DataBackupSettingsPage({super.key, required this.controller});

  final OpenGymController controller;

  Future<void> _shareTextFile({
    required BuildContext context,
    required String content,
    required String filename,
    required String mimeType,
    required String clipboardFallbackLabel,
  }) async {
    try {
      final bytes = Uint8List.fromList(utf8.encode(content));
      await SharePlus.instance.share(
        ShareParams(
          files: <XFile>[
            XFile.fromData(bytes, name: filename, mimeType: mimeType),
          ],
          subject: filename,
        ),
      );
      return;
    } catch (_) {
      // Fallback to clipboard on platforms/tests where share sheet is unavailable.
    }
    await Clipboard.setData(ClipboardData(text: content));
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('$clipboardFallbackLabel copied to clipboard.')),
      );
    }
  }

  Future<void> _exportJson(BuildContext context) async {
    final json = await controller.exportBackupJson();
    if (!context.mounted) return;
    await _shareTextFile(
      context: context,
      content: json,
      filename: 'opengym_backup.json',
      mimeType: 'application/json',
      clipboardFallbackLabel: 'Backup JSON',
    );
  }

  Future<void> _importJson(BuildContext context) async {
    String? raw;
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const <String>['json'],
      );
      if (picked.isNotEmpty) {
        final f = picked.single;
        if (f.path != null && !kIsWeb) {
          raw = await File(f.path!).readAsString();
        }
      }
    } catch (_) {}

    if (raw == null && context.mounted) {
      final textCtrl = TextEditingController();
      raw = await showDialog<String>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Restore JSON Backup'),
          content: TextField(
            controller: textCtrl,
            maxLines: 6,
            decoration: const InputDecoration(
              hintText: 'Paste exported OpenGym backup JSON here...',
              border: OutlineInputBorder(),
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(ctx).pop(textCtrl.text),
              child: const Text('Restore'),
            ),
          ],
        ),
      );
    }
    if (raw == null || raw.trim().isEmpty) return;

    try {
      final count = await controller.importBackupJson(raw);
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Restored $count records.')));
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Restore failed: $e')));
      }
    }
  }

  Future<void> _exportCsv(BuildContext context) async {
    final csv = await controller.exportCsv();
    if (!context.mounted) return;
    await _shareTextFile(
      context: context,
      content: csv,
      filename: 'opengym_workouts.csv',
      mimeType: 'text/csv',
      clipboardFallbackLabel: 'Workout CSV',
    );
  }

  Future<void> _exportPdfReport(BuildContext context) async {
    final prefs = controller.preferences;
    final unit = prefs.weightUnit;
    final history = controller.history;
    final totalVolume = controller.totalLifetimeVolume;
    final doc = pw.Document();

    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context _) => <pw.Widget>[
          pw.Header(
            level: 0,
            child: pw.Text(
              'OpenGym Performance Report',
              style: pw.TextStyle(
                fontSize: 22,
                fontWeight: pw.FontWeight.bold,
              ),
            ),
          ),
          pw.Paragraph(
            text:
                'Total workouts: ${history.length}  |  '
                'Lifetime volume: ${totalVolume.toStringAsFixed(0)} $unit  |  '
                'Weekly streak: ${controller.weeklyStreak} wks',
          ),
          pw.SizedBox(height: 12),
          pw.Text(
            'Recent Workouts',
            style: pw.TextStyle(fontSize: 16, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          if (history.isEmpty)
            pw.Text('No completed workouts recorded yet.')
          else
            pw.TableHelper.fromTextArray(
              headers: <String>['Date', 'Workout', 'Sets', 'Volume ($unit)'],
              data: history.take(30).map((w) {
                final date = w.startedAt.length >= 10
                    ? w.startedAt.substring(0, 10)
                    : w.startedAt;
                return <String>[
                  date,
                  w.title,
                  '${w.completedSetsCount}',
                  w.totalVolume.toStringAsFixed(0),
                ];
              }).toList(),
            ),
        ],
      ),
    );

    final bytes = await doc.save();
    try {
      await Printing.sharePdf(
        bytes: bytes,
        filename: 'opengym_performance_report.pdf',
      );
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Could not open PDF share sheet: $e')),
        );
      }
    }
  }

  Future<void> _importFromAnotherApp(BuildContext context) async {
    try {
      final picked = await FilePicker.pickFiles(
        type: FileType.custom,
        allowedExtensions: const <String>['csv', 'xml'],
      );
      if (picked.isEmpty) return;
      final file = picked.single;
      String raw;
      if (file.path != null && !kIsWeb) {
        raw = await File(file.path!).readAsString();
      } else {
        return;
      }

      if (file.name.toLowerCase().endsWith('.xml')) {
        final workoutTags = RegExp(r'<Workout\b').allMatches(raw).length;
        if (context.mounted) {
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              title: const Text('XML Import Preview'),
              content: Text(
                'File: ${file.name}\n'
                'Detected $workoutTags XML workout entries.\n'
                'For Apple Health XML, use Android Health Connect or export CSV from Strong / Hevy / FitNotes.',
              ),
              actions: <Widget>[
                FilledButton(
                  onPressed: () => Navigator.of(ctx).pop(),
                  child: const Text('OK'),
                ),
              ],
            ),
          );
        }
        return;
      }

      final result = await controller.importCsv(raw);
      if (context.mounted) {
        await showDialog<void>(
          context: context,
          builder: (ctx) => AlertDialog(
            title: const Text('Import Summary'),
            content: Text(
              'File: ${file.name}\n'
              'Detected format: ${result.detectedFormat}\n'
              'Workouts imported: ${result.workoutsImported}\n'
              'Sets imported: ${result.setsImported}',
            ),
            actions: <Widget>[
              FilledButton(
                onPressed: () => Navigator.of(ctx).pop(),
                child: const Text('Done'),
              ),
            ],
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Import failed: $e')));
      }
    }
  }

  Future<void> _showHevyImportModal(BuildContext context) async {
    final keyCtrl = TextEditingController();
    final apiKey = await showDialog<String>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Import from Hevy'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: <Widget>[
            const Text(
              'Enter your Hevy Pro API key to import workouts directly.',
            ),
            const SizedBox(height: 12),
            TextField(
              controller: keyCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Hevy API Key',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.of(ctx).pop(keyCtrl.text.trim()),
            child: const Text('Import'),
          ),
        ],
      ),
    );
    if (apiKey == null || apiKey.isEmpty) return;

    try {
      final result = await controller.importFromHevyApi(apiKey: apiKey);
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              'Imported ${result.workoutsImported} workouts '
              '(${result.setsImported} sets) from Hevy.',
            ),
          ),
        );
      }
    } catch (e) {
      if (context.mounted) {
        ScaffoldMessenger.of(
          context,
        ).showSnackBar(SnackBar(content: Text('Hevy import failed: $e')));
      }
    }
  }

  Future<void> _showWebDavDialog(BuildContext context) async {
    final urlCtrl = TextEditingController();
    final userCtrl = TextEditingController();
    final passCtrl = TextEditingController();
    await showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        title: const Text('WebDAV Backup'),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            TextField(
              controller: urlCtrl,
              decoration: const InputDecoration(
                labelText: 'WebDAV File URL',
                hintText:
                    'https://cloud.example.com/remote.php/dav/.../opengym.json',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: userCtrl,
              decoration: const InputDecoration(
                labelText: 'Username',
                border: OutlineInputBorder(),
              ),
            ),
            const SizedBox(height: 10),
            TextField(
              controller: passCtrl,
              obscureText: true,
              decoration: const InputDecoration(
                labelText: 'Password / App Token',
                border: OutlineInputBorder(),
              ),
            ),
          ],
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Close'),
          ),
          TextButton(
            onPressed: () async {
              try {
                final count = await controller.restoreFromWebDav(
                  fileUrl: urlCtrl.text,
                  username: userCtrl.text,
                  password: passCtrl.text,
                );
                if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(
                      content: Text('Restored $count records via WebDAV.'),
                    ),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('WebDAV restore failed: $e')),
                  );
                }
              }
            },
            child: const Text('Restore'),
          ),
          FilledButton(
            onPressed: () async {
              try {
                await controller.backupToWebDav(
                  fileUrl: urlCtrl.text,
                  username: userCtrl.text,
                  password: passCtrl.text,
                );
                if (dialogContext.mounted) Navigator.of(dialogContext).pop();
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    const SnackBar(content: Text('Uploaded backup to WebDAV.')),
                  );
                }
              } catch (e) {
                if (context.mounted) {
                  ScaffoldMessenger.of(context).showSnackBar(
                    SnackBar(content: Text('WebDAV upload failed: $e')),
                  );
                }
              }
            },
            child: const Text('Upload'),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteWorkouts(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Delete workouts only?'),
        content: const Text(
          'This removes all logged workout history while keeping your '
          'routines, custom exercises, and preferences.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Delete workouts'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.deleteWorkoutsOnly();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('Workout history deleted.')),
        );
      }
    }
  }

  Future<void> _confirmResetEverything(BuildContext context) async {
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Reset everything?'),
        content: const Text(
          'This permanently deletes all workouts, routines, measurements, '
          'photos, and settings, restoring OpenGym to factory defaults.',
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Reset everything'),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await controller.resetEverything();
      if (context.mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('OpenGym reset to defaults.')),
        );
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final errorColor = Theme.of(context).colorScheme.error;
    return Scaffold(
      appBar: AppBar(title: const Text('Data & backup')),
      body: ListView(
        children: <Widget>[
          ListTile(
            leading: const Icon(Icons.upload_file_outlined),
            title: const Text('Export Local Backup (JSON)'),
            subtitle: const Text('Share or save a full JSON backup file'),
            onTap: () => _exportJson(context),
          ),
          ListTile(
            leading: const Icon(Icons.download_outlined),
            title: const Text('Restore from JSON Backup'),
            subtitle: const Text('Pick a .json backup file or paste JSON'),
            onTap: () => _importJson(context),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.picture_as_pdf_outlined),
            title: const Text('Performance report (PDF)'),
            subtitle: const Text('Generate a shareable workout summary PDF'),
            onTap: () => _exportPdfReport(context),
          ),
          ListTile(
            leading: const Icon(Icons.table_chart_outlined),
            title: const Text('Export as spreadsheet (CSV)'),
            subtitle: const Text('Export all sets and workouts as CSV'),
            onTap: () => _exportCsv(context),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.file_open_outlined),
            title: const Text('Import from another app'),
            subtitle: const Text(
              'Import Strong, Hevy, FitNotes CSV or Apple Health XML',
            ),
            onTap: () => _importFromAnotherApp(context),
          ),
          ListTile(
            leading: const Icon(Icons.cloud_download_outlined),
            title: const Text('Import from Hevy'),
            subtitle: const Text('Fetch workouts using your Hevy API key'),
            onTap: () => _showHevyImportModal(context),
          ),
          const Divider(),
          ListTile(
            leading: const Icon(Icons.cloud_upload_outlined),
            title: const Text('WebDAV Backup / Restore'),
            subtitle: const Text('Upload or restore snapshot via WebDAV URL'),
            onTap: () => _showWebDavDialog(context),
          ),
          const Divider(),
          ListTile(
            leading: Icon(Icons.delete_sweep_outlined, color: errorColor),
            title: Text(
              'Delete workouts only',
              style: TextStyle(color: errorColor),
            ),
            subtitle: const Text(
              'Clear workout history while keeping plans & settings',
            ),
            onTap: () => _confirmDeleteWorkouts(context),
          ),
          ListTile(
            leading: Icon(Icons.warning_amber_outlined, color: errorColor),
            title: Text(
              'Reset everything',
              style: TextStyle(color: errorColor),
            ),
            subtitle: const Text('Erase all OpenGym data and restore defaults'),
            onTap: () => _confirmResetEverything(context),
          ),
        ],
      ),
    );
  }
}
