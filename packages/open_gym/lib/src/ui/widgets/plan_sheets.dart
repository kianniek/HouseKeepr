import 'dart:convert';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:health_keepr/health_keepr.dart';
import 'package:mobile_scanner/mobile_scanner.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import 'package:share_plus/share_plus.dart';

import '../../data/exercise_catalog.dart';
import '../../models/exercise.dart';
import '../../models/exercise_set.dart';
import '../../models/server_connection.dart';
import '../../models/workout_template.dart';
import '../../state/open_gym_controller.dart';
import '../../state/progression_service.dart';
import '../exercise_library_screen.dart';
import '../programmes_screen.dart';
import 'exercise_media_view.dart';
import 'routine_glyph_icon.dart';
import 'undo_toast.dart';

/// Human-readable label for a `WorkoutTemplate.routineType`.
String routineTypeLabel(String type) {
  return switch (type) {
    'circuit' => 'Circuit',
    'amrap' => 'AMRAP',
    'emom' => 'EMOM',
    'intervals' => 'Intervals',
    'runwalk' => 'Run/walk program',
    _ => 'Regular',
  };
}

/// Opens the top-right Plan options sheet matching
/// `Plan/plan_routines_share_sheet.png`.
Future<void> showPlanOptionsSheet(
  BuildContext context, {
  required OpenGymController controller,
  required ValueChanged<WorkoutTemplate> onOpenRoutine,
}) {
  final hasRoutines = controller.templates.any((t) => t.entries.isNotEmpty);

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetCtx) {
      final theme = Theme.of(sheetCtx);
      final colorScheme = theme.colorScheme;

      Widget optionCard({
        required IconData icon,
        required String title,
        String? subtitle,
        bool enabled = true,
        required VoidCallback onTap,
      }) {
        return Card(
          margin: const EdgeInsets.only(bottom: 8),
          child: ListTile(
            enabled: enabled,
            leading: Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                color: colorScheme.surfaceContainerHighest,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Icon(icon, size: 20),
            ),
            title: Text(title),
            subtitle: subtitle != null ? Text(subtitle) : null,
            onTap: enabled ? onTap : null,
          ),
        );
      }

      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.72,
        maxChildSize: 0.92,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: <Widget>[
            Text(
              'Plan',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            if (!hasRoutines) ...<Widget>[
              const SizedBox(height: 4),
              Text(
                'Add an exercise to a routine first. An empty plan has nothing to share.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: colorScheme.onSurfaceVariant,
                ),
              ),
            ],
            const SizedBox(height: 12),
            optionCard(
              icon: Icons.ios_share_rounded,
              title: 'Export plan file',
              subtitle:
                  'A small file a friend can import into their own ${OpenGymStrings.moduleName}. Routines only, none of your workouts or weigh-ins.',
              enabled: hasRoutines,
              onTap: () async {
                final payload = await controller.exportPlanJson();
                if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                try {
                  final bytes = Uint8List.fromList(utf8.encode(payload));
                  await SharePlus.instance.share(
                    ShareParams(
                      files: <XFile>[
                        XFile.fromData(
                          bytes,
                          mimeType: 'application/json',
                          name: 'opengym-plan.json',
                        ),
                      ],
                      subject: '${OpenGymStrings.moduleName} Training Plan',
                      text: '${OpenGymStrings.moduleName} training plan export',
                    ),
                  );
                } catch (_) {
                  await Clipboard.setData(ClipboardData(text: payload));
                  if (context.mounted) {
                    showOpenGymUndoToast(
                      context,
                      message: 'Plan JSON copied to clipboard.',
                    );
                  }
                }
              },
            ),
            optionCard(
              icon: Icons.description_outlined,
              title: 'Print / Save as PDF',
              enabled: hasRoutines,
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _printOrSavePlanPdf(context, controller);
              },
            ),
            optionCard(
              icon: Icons.download_outlined,
              title: 'Import a plan file',
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _importPlanFileOrPaste(context, controller);
              },
            ),
            optionCard(
              icon: Icons.qr_code_scanner_rounded,
              title: 'Scan a QR code',
              subtitle:
                  'A routine from a friend’s phone, the website or the poster by the squat rack.',
              onTap: () {
                Navigator.of(sheetCtx).pop();
                _scanQrOrPastePlan(context, controller);
              },
            ),
            optionCard(
              icon: Icons.assignment_outlined,
              title: 'Load starter plan',
              onTap: () {
                Navigator.of(sheetCtx).pop();
                showStarterPlanSheet(context, controller: controller);
              },
            ),
            optionCard(
              icon: Icons.history_rounded,
              title: 'Routine from a past workout',
              enabled: controller.history.isNotEmpty,
              onTap: () async {
                Navigator.of(sheetCtx).pop();
                await _showRoutineFromPastWorkoutSheet(
                  context,
                  controller: controller,
                  onOpenRoutine: onOpenRoutine,
                );
              },
            ),
            optionCard(
              icon: Icons.calendar_today_outlined,
              title: 'Programmes',
              subtitle:
                  'Your routines as a block of weeks, with starter programmes to try.',
              onTap: () {
                Navigator.of(sheetCtx).pop();
                Navigator.of(context).push<void>(
                  MaterialPageRoute<void>(
                    builder: (_) => ProgrammesScreen(controller: controller),
                  ),
                );
              },
            ),
            optionCard(
              icon: Icons.tune_rounded,
              title: 'Weekly sets per muscle',
              subtitle: 'Customize MEV–MRV target ranges for 13 muscles.',
              onTap: () {
                Navigator.of(sheetCtx).pop();
                showWeeklyMuscleRangesSheet(context, controller: controller);
              },
            ),
          ],
        ),
      );
    },
  );
}

Future<void> _printOrSavePlanPdf(
  BuildContext context,
  OpenGymController controller,
) async {
  final unit = controller.preferences.weightUnit;
  final routines = controller.templates
      .where((t) => t.entries.isNotEmpty)
      .toList();
  try {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pwCtx) => <pw.Widget>[
          pw.Header(
            level: 0,
            child: pw.Text(
              '${OpenGymStrings.moduleName} Training Plan',
              style: pw.TextStyle(fontSize: 22, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.SizedBox(height: 8),
          ...routines.expand(
            (t) => <pw.Widget>[
              pw.Container(
                margin: const pw.EdgeInsets.only(top: 10, bottom: 4),
                child: pw.Text(
                  '${t.name} (${t.entries.length} exercises)',
                  style: pw.TextStyle(
                    fontSize: 15,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
              ),
              if (t.description.trim().isNotEmpty)
                pw.Padding(
                  padding: const pw.EdgeInsets.only(bottom: 4),
                  child: pw.Text(
                    t.description.trim(),
                    style: const pw.TextStyle(fontSize: 10),
                  ),
                ),
              ...t.entries.map(
                (e) => pw.Padding(
                  padding: const pw.EdgeInsets.only(left: 10, bottom: 2),
                  child: pw.Text(
                    '• ${e.exerciseName}: ${e.prescriptionSummary(unit)}',
                    style: const pw.TextStyle(fontSize: 11),
                  ),
                ),
              ),
              pw.Divider(),
            ],
          ),
        ],
      ),
    );
    await Printing.layoutPdf(
      onLayout: (_) async => doc.save(),
      name: 'opengym-plan.pdf',
    );
  } catch (e) {
    if (context.mounted) {
      showOpenGymUndoToast(context, message: 'PDF export failed: $e');
    }
  }
}

Future<void> _importPlanFileOrPaste(
  BuildContext context,
  OpenGymController controller,
) async {
  try {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: <String>['json'],
    );
    if (files.isNotEmpty) {
      final path = files.first.path;
      if (path != null && path.isNotEmpty) {
        final raw = await File(path).readAsString();
        if (!context.mounted) return;
        await _importPlanFromRaw(context, controller, raw);
        return;
      }
    }
  } catch (_) {
    // Fall back to paste dialog below.
  }
  if (!context.mounted) return;
  await _showImportPlanDialog(context, controller);
}

Future<void> _scanQrOrPastePlan(
  BuildContext context,
  OpenGymController controller,
) async {
  final scanned = await showDialog<String>(
    context: context,
    builder: (dialogCtx) {
      bool handled = false;
      return AlertDialog(
        title: const Text('Scan Routine QR Code'),
        content: SizedBox(
          width: 300,
          height: 300,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(12),
            child: MobileScanner(
              onDetect: (capture) {
                if (handled) return;
                for (final barcode in capture.barcodes) {
                  final raw = barcode.rawValue;
                  if (raw != null && raw.trim().isNotEmpty) {
                    handled = true;
                    Navigator.of(dialogCtx).pop(raw);
                    break;
                  }
                }
              },
            ),
          ),
        ),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogCtx).pop(),
            child: const Text('Cancel'),
          ),
          FilledButton.tonal(
            onPressed: () => Navigator.of(dialogCtx).pop('__paste__'),
            child: const Text('Paste instead'),
          ),
        ],
      );
    },
  );
  if (!context.mounted || scanned == null) return;
  if (scanned == '__paste__') {
    await _showImportPlanDialog(
      context,
      controller,
      title: 'Paste Routine QR Payload',
    );
  } else {
    await _importPlanFromRaw(context, controller, scanned);
  }
}

Future<void> _showImportPlanDialog(
  BuildContext context,
  OpenGymController controller, {
  String title = 'Import Plan JSON',
}) async {
  final textCtrl = TextEditingController();
  final raw = await showDialog<String>(
    context: context,
    builder: (dialogCtx) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: textCtrl,
        maxLines: 6,
        decoration: const InputDecoration(
          hintText: 'Paste exported ${OpenGymStrings.moduleName} plan JSON...',
          border: OutlineInputBorder(),
        ),
      ),
      actions: <Widget>[
        TextButton(
          onPressed: () => Navigator.of(dialogCtx).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () => Navigator.of(dialogCtx).pop(textCtrl.text),
          child: const Text('Import'),
        ),
      ],
    ),
  );
  if (raw == null || raw.trim().isEmpty || !context.mounted) return;
  await _importPlanFromRaw(context, controller, raw);
}

Future<void> _importPlanFromRaw(
  BuildContext context,
  OpenGymController controller,
  String raw,
) async {
  try {
    final imported = await controller.importPlanJson(raw.trim());
    if (context.mounted) {
      showOpenGymUndoToast(
        context,
        message: 'Imported $imported routine${imported == 1 ? '' : 's'}.',
      );
    }
  } catch (_) {
    try {
      final decoded = jsonDecode(raw.trim());
      final rawList = decoded is Map && decoded['routines'] is List
          ? decoded['routines'] as List<dynamic>
          : (decoded is List ? decoded : <dynamic>[decoded]);
      int imported = 0;
      for (final item in rawList) {
        if (item is Map) {
          final parsed = WorkoutTemplate.fromJson(
            Map<String, dynamic>.from(item),
          );
          final fresh = WorkoutTemplate.create(
            name: parsed.name,
            goal: parsed.goal,
            split: parsed.split,
            description: parsed.description,
            iconKey: parsed.iconKey,
            progressionPolicy: parsed.progressionPolicy,
            routineType: parsed.routineType,
            isDeload: parsed.isDeload,
            entries: parsed.entries,
          );
          await controller.saveTemplate(fresh);
          imported++;
        }
      }
      if (context.mounted) {
        showOpenGymUndoToast(
          context,
          message: 'Imported $imported routine${imported == 1 ? '' : 's'}.',
        );
      }
    } catch (e) {
      if (context.mounted) {
        showOpenGymUndoToast(context, message: 'Import failed: $e');
      }
    }
  }
}

String _formatWorkoutDate(String iso) {
  final dt = DateTime.tryParse(iso)?.toLocal();
  if (dt == null) return iso;
  const months = <String>[
    'Jan',
    'Feb',
    'Mar',
    'Apr',
    'May',
    'Jun',
    'Jul',
    'Aug',
    'Sep',
    'Oct',
    'Nov',
    'Dec',
  ];
  final month = months[(dt.month - 1).clamp(0, 11)];
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$month ${dt.day}, ${dt.year} · $hh:$mm';
}

Future<void> _showRoutineFromPastWorkoutSheet(
  BuildContext context, {
  required OpenGymController controller,
  required ValueChanged<WorkoutTemplate> onOpenRoutine,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetCtx) {
      final theme = Theme.of(sheetCtx);
      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: <Widget>[
          Text(
            'Routine from a past workout',
            style: theme.textTheme.titleLarge?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          ...controller.history.take(15).map((log) {
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                title: Text(log.title),
                subtitle: Text(
                  '${_formatWorkoutDate(log.startedAt)} · ${log.entries.length} exercises',
                ),
                trailing: const Icon(Icons.add),
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  final created = await controller.createRoutineFromWorkoutLog(
                    log,
                  );
                  onOpenRoutine(created);
                },
              ),
            );
          }),
        ],
      );
    },
  );
}

/// Opens the Starter Plan chooser sheet matching `starterPlanSheet`.
Future<void> showStarterPlanSheet(
  BuildContext context, {
  required OpenGymController controller,
}) {
  final plans = ExerciseCatalog.starterPlans();
  final gymPlans = plans.where((p) => !p.id.startsWith('away_')).toList();
  final awayPlans = plans.where((p) => p.id.startsWith('away_')).toList();

  Widget buildPlanTile(
    BuildContext sheetCtx,
    ({
      String id,
      String title,
      String subtitle,
      List<WorkoutTemplate> templates,
      Map<int, List<String>> weeklySchedule,
    })
    plan,
  ) {
    return Card(
      margin: const EdgeInsets.only(bottom: 8),
      child: ListTile(
        leading: RoutineGlyphBadge(
          iconKey: plan.templates.firstOrNull?.iconKey ?? 'barbell',
        ),
        title: Text(plan.title),
        subtitle: Text(plan.subtitle),
        trailing: const Icon(Icons.chevron_right),
        onTap: () async {
          Navigator.of(sheetCtx).pop();
          await controller.loadStarterPlan(
            plan.templates,
            weekdayMap: plan.weeklySchedule,
          );
          if (context.mounted) {
            showOpenGymUndoToast(context, message: 'Loaded "${plan.title}".');
          }
        },
      ),
    );
  }

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetCtx) {
      final theme = Theme.of(sheetCtx);
      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.78,
        maxChildSize: 0.94,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: <Widget>[
            Text(
              'Load starter plan',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 4),
            Text(
              'Adds balanced starter routines and schedules them for you.',
              style: theme.textTheme.bodySmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              'Gym & Home',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            ...gymPlans.map((p) => buildPlanTile(sheetCtx, p)),
            const SizedBox(height: 12),
            Text(
              'Away from the gym',
              style: theme.textTheme.titleSmall?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 8),
            ...awayPlans.map((p) => buildPlanTile(sheetCtx, p)),
          ],
        ),
      );
    },
  );
}

/// Opens the 13-muscle MEV–MRV weekly target range editor.
Future<void> showWeeklyMuscleRangesSheet(
  BuildContext context, {
  required OpenGymController controller,
}) {
  final ranges = <String, List<int>>{
    for (final entry in OpenGymPreferences.defaultWeeklyMuscleRanges.entries)
      entry.key: List<int>.from(
        controller.preferences.weeklyMuscleRanges[entry.key] ?? entry.value,
      ),
  };

  String labelFor(String key) {
    return key
        .split('_')
        .map((w) => w.isEmpty ? w : '${w[0].toUpperCase()}${w.substring(1)}')
        .join(' ');
  }

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetCtx) => StatefulBuilder(
      builder: (context, setSheetState) {
        final theme = Theme.of(context);
        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.85,
          maxChildSize: 0.95,
          builder: (_, scrollCtrl) => Column(
            children: <Widget>[
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
                child: Row(
                  children: <Widget>[
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: <Widget>[
                          Text(
                            'Weekly sets per muscle',
                            style: theme.textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                          Text(
                            'Minimum effective (MEV) to maximum recoverable (MRV) volume.',
                            style: theme.textTheme.bodySmall?.copyWith(
                              color: theme.colorScheme.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    TextButton(
                      onPressed: () {
                        setSheetState(() {
                          for (final e
                              in OpenGymPreferences
                                  .defaultWeeklyMuscleRanges
                                  .entries) {
                            ranges[e.key] = List<int>.from(e.value);
                          }
                        });
                      },
                      child: const Text('Reset'),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: ListView(
                  controller: scrollCtrl,
                  padding: const EdgeInsets.fromLTRB(16, 4, 16, 16),
                  children: ranges.entries.map((entry) {
                    final mev = entry.value[0].clamp(0, 35);
                    final mrv = entry.value[1].clamp(mev, 35);
                    return Card(
                      margin: const EdgeInsets.only(bottom: 8),
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(14, 10, 14, 6),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: <Widget>[
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: <Widget>[
                                Text(
                                  labelFor(entry.key),
                                  style: theme.textTheme.titleSmall?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '$mev–$mrv sets',
                                  style: theme.textTheme.labelMedium?.copyWith(
                                    color: theme.colorScheme.primary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ],
                            ),
                            RangeSlider(
                              min: 0,
                              max: 35,
                              divisions: 35,
                              values: RangeValues(
                                mev.toDouble(),
                                mrv.toDouble(),
                              ),
                              labels: RangeLabels('$mev', '$mrv'),
                              onChanged: (v) {
                                setSheetState(() {
                                  ranges[entry.key] = <int>[
                                    v.start.round(),
                                    v.end.round(),
                                  ];
                                });
                              },
                            ),
                          ],
                        ),
                      ),
                    );
                  }).toList(),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
                child: SizedBox(
                  width: double.infinity,
                  child: FilledButton(
                    onPressed: () async {
                      await controller.savePreferences(
                        controller.preferences.copyWith(
                          weeklyMuscleRanges: ranges,
                        ),
                      );
                      if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                    },
                    child: const Text('Save ranges'),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// Opens the "Add to the rotation" sheet matching
/// `Plan/plan_schedule_rotation_edit_add_sheet.png`.
Future<void> showAddToRotationSheet(
  BuildContext context, {
  required OpenGymController controller,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetCtx) {
      final theme = Theme.of(sheetCtx);
      final seq = controller.rotationSequence;

      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: <Widget>[
          Text(
            'Add to the rotation',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          if (seq.isNotEmpty)
            Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: const RoutineGlyphBadge(
                  iconKey: 'moon',
                  isRestDay: true,
                ),
                title: const Text('Rest day'),
                subtitle: const Text('A day off before the next one'),
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  await controller.addStopToRotation(
                    OpenGymController.restStopId,
                  );
                },
              ),
            ),
          ...controller.templates.map((t) {
            final alreadyInLoop = seq.contains(t.id);
            return Card(
              margin: const EdgeInsets.only(bottom: 8),
              child: ListTile(
                leading: Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    color: theme.colorScheme.surfaceContainerHighest,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(routineGlyphIconData(t.iconKey), size: 20),
                ),
                title: Text(t.name),
                subtitle: Text(
                  alreadyInLoop
                      ? 'Already in the loop: adds it again'
                      : '${t.entries.length} exercises',
                ),
                onTap: () async {
                  Navigator.of(sheetCtx).pop();
                  await controller.addStopToRotation(t.id);
                },
              ),
            );
          }),
        ],
      );
    },
  );
}

/// Centered confirmation dialog matching
/// `Plan/plan_schedule_rotation_to_fixed_week_dialog.png`.
Future<bool> showBackToFixedWeekDialog(BuildContext context) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (dialogCtx) {
      final theme = Theme.of(dialogCtx);
      return AlertDialog(
        title: const Text('Back to a fixed week?', textAlign: TextAlign.center),
        content: Text(
          'The loop stops. Your weekdays stay as they are, and the loop is saved for later.',
          textAlign: TextAlign.center,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        actionsAlignment: MainAxisAlignment.center,
        actions: <Widget>[
          SizedBox(
            width: double.infinity,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                FilledButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(true),
                  child: const Text('Use Fixed Week'),
                ),
                const SizedBox(height: 6),
                TextButton(
                  onPressed: () => Navigator.of(dialogCtx).pop(false),
                  child: const Text('Cancel'),
                ),
              ],
            ),
          ),
        ],
      );
    },
  );
  return result == true;
}

/// Assigns one or more routines (or Rest day) to a weekday in Fixed Week mode.
Future<void> showDayAssignSheet(
  BuildContext context, {
  required OpenGymController controller,
  required int weekday,
  required String weekdayName,
}) {
  final selectedIds = List<String>.from(
    controller.preferences.weeklySchedule[weekday] ?? const <String>[],
  );
  bool trainSeparately =
      controller.preferences.weeklyTrainSeparately[weekday] ?? false;

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetCtx) => StatefulBuilder(
      builder: (context, setSheetState) {
        final theme = Theme.of(context);
        return ListView(
          shrinkWrap: true,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: <Widget>[
            Text(
              weekdayName,
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Card(
              margin: const EdgeInsets.only(bottom: 10),
              child: ListTile(
                leading: const RoutineGlyphBadge(
                  iconKey: 'moon',
                  isRestDay: true,
                ),
                title: const Text('Rest day'),
                trailing: selectedIds.isEmpty
                    ? Icon(
                        Icons.check_rounded,
                        color: theme.colorScheme.primary,
                      )
                    : null,
                onTap: () {
                  setSheetState(selectedIds.clear);
                },
              ),
            ),
            ...controller.templates.map((t) {
              final checked = selectedIds.contains(t.id);
              return Card(
                margin: const EdgeInsets.only(bottom: 8),
                child: CheckboxListTile(
                  secondary: RoutineGlyphBadge(iconKey: t.iconKey),
                  title: Text(t.name),
                  subtitle: Text('${t.entries.length} exercises'),
                  value: checked,
                  onChanged: (v) {
                    setSheetState(() {
                      if (v == true && !selectedIds.contains(t.id)) {
                        selectedIds.add(t.id);
                      } else {
                        selectedIds.remove(t.id);
                      }
                    });
                  },
                ),
              );
            }),
            if (selectedIds.length >= 2) ...<Widget>[
              const SizedBox(height: 8),
              SegmentedButton<bool>(
                showSelectedIcon: false,
                segments: const <ButtonSegment<bool>>[
                  ButtonSegment<bool>(value: false, label: Text('Together')),
                  ButtonSegment<bool>(value: true, label: Text('Separately')),
                ],
                selected: <bool>{trainSeparately},
                onSelectionChanged: (s) =>
                    setSheetState(() => trainSeparately = s.first),
              ),
            ],
            const SizedBox(height: 14),
            FilledButton(
              onPressed: () async {
                Navigator.of(sheetCtx).pop();
                await controller.setWeekdaySchedule(
                  weekday,
                  selectedIds,
                  trainSeparately: trainSeparately,
                );
              },
              child: const Text('Done'),
            ),
          ],
        );
      },
    ),
  );
}

/// Opens the 9-policy Progression chooser bottom sheet matching
/// `Plan/plan_routines_new_routine_progression_sheet.png`.
Future<String?> showRoutineProgressionSheet(
  BuildContext context, {
  required String currentPolicy,
}) {
  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetCtx) {
      final theme = Theme.of(sheetCtx);
      final colorScheme = theme.colorScheme;

      return DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.85,
        maxChildSize: 0.94,
        builder: (_, scrollCtrl) => ListView(
          controller: scrollCtrl,
          padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
          children: <Widget>[
            Text(
              'Progression',
              style: theme.textTheme.headlineSmall?.copyWith(
                fontWeight: FontWeight.w700,
              ),
            ),
            const SizedBox(height: 12),
            Card(
              child: Column(
                children: ProgressionService.policies.asMap().entries.map((e) {
                  final idx = e.key;
                  final policy = e.value;
                  final selected = policy.key == currentPolicy;
                  return Column(
                    children: <Widget>[
                      if (idx > 0) const Divider(height: 1),
                      ListTile(
                        title: Text(
                          policy.title,
                          style: const TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: Text(policy.description),
                        trailing: selected
                            ? Icon(
                                Icons.check_rounded,
                                color: colorScheme.primary,
                              )
                            : null,
                        onTap: () => Navigator.of(sheetCtx).pop(policy.key),
                      ),
                    ],
                  );
                }).toList(),
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// Opens the Folder chooser bottom sheet matching
/// `Plan/plan_routines_new_routine_folder_sheet.png`.
Future<String?> showRoutineFolderSheet(
  BuildContext context, {
  required String? currentFolder,
  required List<String> existingFolders,
}) {
  final ctrl = TextEditingController(text: currentFolder ?? '');
  final quickChips = <String>{'Archive', ...existingFolders}.toList();

  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetCtx) => StatefulBuilder(
      builder: (context, setSheetState) {
        final theme = Theme.of(context);
        return Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            0,
            16,
            MediaQuery.of(context).viewInsets.bottom + 24,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Text(
                'Folder',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Group routines by block or by goal. Put old ones in Archive, it stays folded.',
                style: theme.textTheme.bodySmall?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: ctrl,
                decoration: InputDecoration(
                  hintText: 'Folder name',
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onChanged: (_) => setSheetState(() {}),
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: <Widget>[
                  ...quickChips.map(
                    (f) => ActionChip(
                      label: Text(f),
                      onPressed: () => setSheetState(() => ctrl.text = f),
                    ),
                  ),
                  if (ctrl.text.isNotEmpty)
                    ActionChip(
                      label: const Text('Clear'),
                      onPressed: () => setSheetState(() => ctrl.clear()),
                    ),
                ],
              ),
              const SizedBox(height: 16),
              FilledButton(
                onPressed: () => Navigator.of(sheetCtx).pop(ctrl.text.trim()),
                child: const Text('Save'),
              ),
            ],
          ),
        );
      },
    ),
  );
}

/// Opens the Routine type chooser bottom sheet matching
/// `Plan/plan_routines_new_routine_type_sheet.png`.
Future<String?> showRoutineTypeSheet(
  BuildContext context, {
  required String currentType,
}) {
  const options = <({String key, String title, String subtitle})>[
    (
      key: 'regular',
      title: 'Regular',
      subtitle: 'Set by set, at your own pace. Supersets welcome.',
    ),
    (
      key: 'circuit',
      title: 'Circuit',
      subtitle: 'Rounds over your stations. Tap Done, move on, repeat.',
    ),
    (
      key: 'amrap',
      title: 'AMRAP',
      subtitle: 'As many rounds as you can before the clock says stop.',
    ),
    (
      key: 'emom',
      title: 'EMOM',
      subtitle:
          'A new interval every minute on the minute. Finish early, rest the rest.',
    ),
    (
      key: 'intervals',
      title: 'Intervals',
      subtitle: 'Work, rest, repeat. Tabata is 20 on, 10 off, 8 times.',
    ),
    (
      key: 'runwalk',
      title: 'Run/walk program',
      subtitle:
          'Run a bit, walk a bit, run a little more each level. Three finished runs move you up.',
    ),
  ];

  return showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (sheetCtx) {
      final theme = Theme.of(sheetCtx);
      final colorScheme = theme.colorScheme;

      return ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: <Widget>[
          Text(
            'Routine type',
            style: theme.textTheme.headlineSmall?.copyWith(
              fontWeight: FontWeight.w700,
            ),
          ),
          const SizedBox(height: 12),
          Card(
            child: Column(
              children: options.asMap().entries.map((item) {
                final idx = item.key;
                final opt = item.value;
                final selected = opt.key == currentType;
                return Column(
                  children: <Widget>[
                    if (idx > 0) const Divider(height: 1),
                    ListTile(
                      title: Text(
                        opt.title,
                        style: const TextStyle(fontWeight: FontWeight.w600),
                      ),
                      subtitle: Text(opt.subtitle),
                      trailing: selected
                          ? Icon(
                              Icons.check_rounded,
                              color: colorScheme.primary,
                            )
                          : null,
                      onTap: () => Navigator.of(sheetCtx).pop(opt.key),
                    ),
                  ],
                );
              }).toList(),
            ),
          ),
        ],
      );
    },
  );
}

/// Opens the per-slot Exercise configuration bottom sheet (`ExConfig`).
Future<void> showExerciseConfigSheet(
  BuildContext context, {
  required OpenGymController controller,
  required WorkoutTemplateEntry entry,
  required ValueChanged<WorkoutTemplateEntry> onSave,
  VoidCallback? onRemove,
}) {
  var current = entry;
  final weightCtrl = TextEditingController(
    text: entry.defaultWeight > 0 ? entry.defaultWeight.toString() : '',
  );
  final noteCtrl = TextEditingController(text: entry.note ?? '');
  final allExConfigs = Map<String, dynamic>.from(
    (controller.preferences.liveWidgetConfig['exerciseConfigs'] as Map?) ??
        const <String, dynamic>{},
  );
  final savedCfg = Map<String, dynamic>.from(
    (allExConfigs[entry.exerciseId] as Map?) ?? const <String, dynamic>{},
  );

  bool isPlaying = true;
  bool bodyweight = (savedCfg['bodyweight'] as bool?) ?? false;
  bool perSide = (savedCfg['perSide'] as bool?) ?? false;
  bool logWithBands = (savedCfg['logWithBands'] as bool?) ?? false;
  bool pyramidSets = (savedCfg['pyramidSets'] as bool?) ?? false;
  int setsToFailure = (savedCfg['setsToFailure'] as num?)?.toInt() ?? 0;
  final tempoCtrl = TextEditingController(
    text: (savedCfg['tempo'] as String?) ?? '',
  );
  int holdSeconds = (savedCfg['holdSeconds'] as num?)?.toInt() ?? 0;
  String unit =
      (savedCfg['weightUnit'] as String?) ?? controller.preferences.weightUnit;
  bool plateLoading = (savedCfg['plateLoading'] as bool?) ?? true;
  double stepKg =
      current.autoProgressionKg ??
      (savedCfg['stepKg'] as num?)?.toDouble() ??
      2.5;
  int restBeforeNext =
      (savedCfg['restBeforeNext'] as num?)?.toInt() ??
      controller.preferences.restBeforeNextExercise;
  int restBetweenWarmups =
      (savedCfg['restBetweenWarmups'] as num?)?.toInt() ??
      controller.preferences.restBetweenWarmups;
  int backoffSets = (savedCfg['backoffSets'] as num?)?.toInt() ?? 0;
  final backups = List<String>.from(
    (savedCfg['backups'] as List<dynamic>?)?.map((e) => e.toString()) ??
        const <String>[],
  );

  String metricLabel(ExerciseMode m) => switch (m) {
    ExerciseMode.time => 'Sec',
    ExerciseMode.distance => 'Dist (m)',
    ExerciseMode.cardio => 'Cardio (min)',
    ExerciseMode.reps => 'Reps',
  };

  int metricValue(WorkoutTemplateEntry e) => switch (e.mode) {
    ExerciseMode.time => e.targetDurationSeconds ?? 30,
    ExerciseMode.distance => (e.targetDistanceMeters ?? 100).round(),
    ExerciseMode.cardio => ((e.targetDurationSeconds ?? 1200) / 60).round(),
    ExerciseMode.reps => e.targetReps,
  };

  int metricStep(ExerciseMode m) => switch (m) {
    ExerciseMode.time => 5,
    ExerciseMode.distance => 10,
    ExerciseMode.cardio => 5,
    ExerciseMode.reps => 1,
  };

  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetCtx) => StatefulBuilder(
      builder: (context, setSheetState) {
        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;
        final ex = controller.exercises
            .where((e) => e.id == current.exerciseId)
            .firstOrNull;
        final isFav = controller.preferences.favoriteExerciseIds.contains(
          current.exerciseId,
        );

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.88,
          maxChildSize: 0.96,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: <Widget>[
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      current.exerciseName,
                      style: theme.textTheme.titleLarge?.copyWith(
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  IconButton(
                    tooltip: isFav
                        ? 'Remove from favourites'
                        : 'Add to favourites',
                    icon: Icon(
                      isFav ? Icons.favorite : Icons.favorite_border,
                      color: isFav ? colorScheme.error : null,
                    ),
                    onPressed: () async {
                      await controller.toggleExerciseFavorite(
                        current.exerciseId,
                      );
                      setSheetState(() {});
                    },
                  ),
                  FilledButton(
                    onPressed: () async {
                      final w =
                          double.tryParse(
                            weightCtrl.text.replaceAll(',', '.'),
                          ) ??
                          0;
                      allExConfigs[current.exerciseId] = <String, dynamic>{
                        'bodyweight': bodyweight,
                        'perSide': perSide,
                        'logWithBands': logWithBands,
                        'pyramidSets': pyramidSets,
                        'setsToFailure': setsToFailure,
                        'tempo': tempoCtrl.text.trim(),
                        'holdSeconds': holdSeconds,
                        'weightUnit': unit,
                        'plateLoading': plateLoading,
                        'stepKg': stepKg,
                        'restBeforeNext': restBeforeNext,
                        'restBetweenWarmups': restBetweenWarmups,
                        'backoffSets': backoffSets,
                        'backups': backups,
                      };
                      final nextLive = Map<String, dynamic>.from(
                        controller.preferences.liveWidgetConfig,
                      )..['exerciseConfigs'] = allExConfigs;
                      await controller.savePreferences(
                        controller.preferences.copyWith(
                          liveWidgetConfig: nextLive,
                        ),
                      );
                      onSave(
                        current.copyWith(
                          defaultWeight: w,
                          autoProgressionKg: stepKg,
                          note: noteCtrl.text.trim(),
                          clearNote: noteCtrl.text.trim().isEmpty,
                        ),
                      );
                      if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                    },
                    child: const Text('Save'),
                  ),
                ],
              ),
              if (ex != null && !ex.isCustom) ...<Widget>[
                const SizedBox(height: 8),
                ExerciseAnimationView(
                  exerciseId: ex.id,
                  controller: controller,
                  height: 160,
                  isPlaying: isPlaying,
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: Alignment.centerRight,
                  child: TextButton.icon(
                    onPressed: () =>
                        setSheetState(() => isPlaying = !isPlaying),
                    icon: Icon(
                      isPlaying
                          ? Icons.pause_rounded
                          : Icons.play_arrow_rounded,
                      size: 18,
                    ),
                    label: Text(
                      isPlaying ? 'Pause animation' : 'Play animation',
                    ),
                  ),
                ),
              ],
              if (ex != null && ex.muscleWeights.isNotEmpty) ...<Widget>[
                const SizedBox(height: 6),
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: ex.muscleWeights.entries
                      .where((m) => m.value > 0)
                      .map(
                        (m) => Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text(
                            '${m.key} ${(m.value * 100).round()}%',
                            style: theme.textTheme.labelSmall,
                          ),
                        ),
                      )
                      .toList(),
                ),
              ],
              if (ex != null && ex.description.isNotEmpty) ...<Widget>[
                const SizedBox(height: 8),
                Text(
                  ex.description,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
              const SizedBox(height: 12),
              Text('Logging mode', style: theme.textTheme.labelLarge),
              const SizedBox(height: 6),
              SegmentedButton<ExerciseMode>(
                showSelectedIcon: false,
                segments: const <ButtonSegment<ExerciseMode>>[
                  ButtonSegment<ExerciseMode>(
                    value: ExerciseMode.reps,
                    label: Text('Reps'),
                  ),
                  ButtonSegment<ExerciseMode>(
                    value: ExerciseMode.time,
                    label: Text('Time'),
                  ),
                  ButtonSegment<ExerciseMode>(
                    value: ExerciseMode.distance,
                    label: Text('Dist'),
                  ),
                  ButtonSegment<ExerciseMode>(
                    value: ExerciseMode.cardio,
                    label: Text('Cardio'),
                  ),
                ],
                selected: <ExerciseMode>{current.mode},
                onSelectionChanged: (s) => setSheetState(
                  () => current = current.copyWith(mode: s.first),
                ),
              ),
              const SizedBox(height: 14),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: weightCtrl,
                      keyboardType: const TextInputType.numberWithOptions(
                        decimal: true,
                      ),
                      decoration: InputDecoration(
                        labelText: 'Start weight ($unit)',
                        border: const OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<String?>(
                      initialValue: current.progressionPolicy,
                      isExpanded: true,
                      decoration: const InputDecoration(
                        labelText: 'Progression',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: <DropdownMenuItem<String?>>[
                        const DropdownMenuItem<String?>(
                          value: null,
                          child: Text('Routine default'),
                        ),
                        ...ProgressionService.policies.map(
                          (p) => DropdownMenuItem<String?>(
                            value: p.key,
                            child: Text(p.title),
                          ),
                        ),
                      ],
                      onChanged: (v) {
                        setSheetState(() {
                          current = v == null
                              ? current.copyWith(clearProgressionPolicy: true)
                              : current.copyWith(progressionPolicy: v);
                        });
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _ConfigCounter(
                      label: 'Sets',
                      value: current.targetSets,
                      onChanged: (v) => setSheetState(
                        () => current = current.copyWith(targetSets: v),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ConfigCounter(
                      label: metricLabel(current.mode),
                      value: metricValue(current),
                      step: metricStep(current.mode),
                      onChanged: (v) => setSheetState(() {
                        switch (current.mode) {
                          case ExerciseMode.time:
                            current = current.copyWith(
                              targetDurationSeconds: v,
                            );
                          case ExerciseMode.distance:
                            current = current.copyWith(
                              targetDistanceMeters: v.toDouble(),
                            );
                          case ExerciseMode.cardio:
                            current = current.copyWith(
                              targetDurationSeconds: v * 60,
                            );
                          case ExerciseMode.reps:
                            current = current.copyWith(targetReps: v);
                        }
                      }),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ConfigCounter(
                      label: 'Rest (s)',
                      value: current.restSeconds,
                      min: 0,
                      step: 15,
                      onChanged: (v) => setSheetState(
                        () => current = current.copyWith(restSeconds: v),
                      ),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Row(
                children: <Widget>[
                  Expanded(
                    child: DropdownButtonFormField<String>(
                      initialValue: current.warmupMode,
                      decoration: const InputDecoration(
                        labelText: 'Warm-ups',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: const <DropdownMenuItem<String>>[
                        DropdownMenuItem<String>(
                          value: 'auto',
                          child: Text('Auto ramp'),
                        ),
                        DropdownMenuItem<String>(
                          value: 'none',
                          child: Text('None'),
                        ),
                        DropdownMenuItem<String>(
                          value: 'custom',
                          child: Text('Custom'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          setSheetState(
                            () => current = current.copyWith(warmupMode: v),
                          );
                        }
                      },
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<SetType>(
                      initialValue: current.intensifierType,
                      decoration: const InputDecoration(
                        labelText: 'Set type',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: const <DropdownMenuItem<SetType>>[
                        DropdownMenuItem<SetType>(
                          value: SetType.straight,
                          child: Text('Straight'),
                        ),
                        DropdownMenuItem<SetType>(
                          value: SetType.dropset,
                          child: Text('Drop set'),
                        ),
                        DropdownMenuItem<SetType>(
                          value: SetType.restpause,
                          child: Text('Rest-pause'),
                        ),
                        DropdownMenuItem<SetType>(
                          value: SetType.cluster,
                          child: Text('Cluster'),
                        ),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          setSheetState(
                            () =>
                                current = current.copyWith(intensifierType: v),
                          );
                        }
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _ConfigCounter(
                      label: 'Rest before next (s)',
                      value: restBeforeNext,
                      min: 0,
                      step: 15,
                      onChanged: (v) => setSheetState(() => restBeforeNext = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ConfigCounter(
                      label: 'Rest warm-ups (s)',
                      value: restBetweenWarmups,
                      min: 0,
                      step: 15,
                      onChanged: (v) =>
                          setSheetState(() => restBetweenWarmups = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: _ConfigCounter(
                      label: 'Sets to failure',
                      value: setsToFailure,
                      min: 0,
                      onChanged: (v) => setSheetState(() => setsToFailure = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ConfigCounter(
                      label: 'Hold each rep (s)',
                      value: holdSeconds,
                      min: 0,
                      onChanged: (v) => setSheetState(() => holdSeconds = v),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: _ConfigCounter(
                      label: 'Back-off sets',
                      value: backoffSets,
                      min: 0,
                      onChanged: (v) => setSheetState(() => backoffSets = v),
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: TextField(
                      controller: tempoCtrl,
                      decoration: const InputDecoration(
                        labelText: 'Tempo',
                        hintText: 'e.g. 3-1-1-0',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: DropdownButtonFormField<double>(
                      initialValue:
                          const <double>[1.25, 2.5, 5.0, 10.0].contains(stepKg)
                          ? stepKg
                          : 2.5,
                      decoration: const InputDecoration(
                        labelText: 'Step (kg)',
                        border: OutlineInputBorder(),
                        isDense: true,
                      ),
                      items: const <double>[1.25, 2.5, 5.0, 10.0]
                          .map(
                            (v) => DropdownMenuItem<double>(
                              value: v,
                              child: Text('$v kg'),
                            ),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setSheetState(() => stepKg = v);
                      },
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Row(
                children: <Widget>[
                  Expanded(
                    child: Text(
                      'Weight unit',
                      style: theme.textTheme.bodyMedium,
                    ),
                  ),
                  SegmentedButton<String>(
                    showSelectedIcon: false,
                    segments: const <ButtonSegment<String>>[
                      ButtonSegment<String>(value: 'kg', label: Text('kg')),
                      ButtonSegment<String>(value: 'lb', label: Text('lb')),
                    ],
                    selected: <String>{unit},
                    onSelectionChanged: (s) =>
                        setSheetState(() => unit = s.first),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text('Deload 1RM (%)', style: theme.textTheme.bodyMedium),
                  Text(
                    '${(current.deloadFactor * 100).round()}%',
                    style: theme.textTheme.labelLarge?.copyWith(
                      color: colorScheme.primary,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
              Slider(
                min: 50,
                max: 100,
                divisions: 10,
                value: (current.deloadFactor * 100).clamp(50, 100),
                label: '${(current.deloadFactor * 100).round()}%',
                onChanged: (v) => setSheetState(
                  () => current = current.copyWith(deloadFactor: v / 100.0),
                ),
              ),
              Card(
                child: Column(
                  children: <Widget>[
                    SwitchListTile(
                      dense: true,
                      title: const Text('Bodyweight'),
                      value: bodyweight,
                      onChanged: (v) => setSheetState(() => bodyweight = v),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      dense: true,
                      title: const Text('Per side'),
                      value: perSide,
                      onChanged: (v) => setSheetState(() => perSide = v),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      dense: true,
                      title: const Text('Log with bands'),
                      value: logWithBands,
                      onChanged: (v) => setSheetState(() => logWithBands = v),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      dense: true,
                      title: const Text('Pyramid sets'),
                      value: pyramidSets,
                      onChanged: (v) => setSheetState(() => pyramidSets = v),
                    ),
                    const Divider(height: 1),
                    SwitchListTile(
                      dense: true,
                      title: const Text('Plate loading'),
                      value: plateLoading,
                      onChanged: (v) => setSheetState(() => plateLoading = v),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 10),
              ListTile(
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                  side: BorderSide(color: colorScheme.outlineVariant),
                ),
                title: const Text('Backups'),
                subtitle: Text(
                  backups.isEmpty
                      ? 'None — tap to add substitute exercises'
                      : backups.join(', '),
                ),
                trailing: const Icon(Icons.add),
                onTap: () async {
                  final picked = await Navigator.of(context).push<Exercise>(
                    MaterialPageRoute<Exercise>(
                      builder: (_) => ExerciseLibraryScreen(
                        controller: controller,
                        isPicker: true,
                      ),
                    ),
                  );
                  if (picked != null && !backups.contains(picked.name)) {
                    setSheetState(() => backups.add(picked.name));
                  }
                },
              ),
              const SizedBox(height: 10),
              TextField(
                controller: noteCtrl,
                decoration: const InputDecoration(
                  labelText: 'Exercise note (optional)',
                  border: OutlineInputBorder(),
                ),
                maxLines: 2,
              ),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: () async {
                  final picked = await Navigator.of(context).push<Exercise>(
                    MaterialPageRoute<Exercise>(
                      builder: (_) => ExerciseLibraryScreen(
                        controller: controller,
                        isPicker: true,
                      ),
                    ),
                  );
                  if (picked != null) {
                    setSheetState(() {
                      current = current.copyWith(
                        exerciseId: picked.id,
                        exerciseName: picked.name,
                        bodyPart: picked.bodyPart,
                        equipment: picked.equipment,
                      );
                    });
                  }
                },
                icon: const Icon(Icons.swap_horiz_rounded),
                label: const Text('Replace exercise'),
              ),
              if (onRemove != null) ...<Widget>[
                const SizedBox(height: 8),
                OutlinedButton.icon(
                  style: OutlinedButton.styleFrom(
                    foregroundColor: colorScheme.error,
                  ),
                  onPressed: () {
                    Navigator.of(sheetCtx).pop();
                    onRemove();
                  },
                  icon: const Icon(Icons.delete_outline),
                  label: const Text('Remove from routine'),
                ),
              ],
            ],
          ),
        );
      },
    ),
  );
}

class _ConfigCounter extends StatelessWidget {
  const _ConfigCounter({
    required this.label,
    required this.value,
    required this.onChanged,
    this.min = 1,
    this.step = 1,
  });

  final String label;
  final int value;
  final int min;
  final int step;
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 8),
        child: Column(
          children: <Widget>[
            Text(label, style: theme.textTheme.labelSmall),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceEvenly,
              children: <Widget>[
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.remove, size: 16),
                  onPressed: value - step >= min
                      ? () => onChanged(value - step)
                      : null,
                ),
                Text(
                  '$value',
                  style: theme.textTheme.titleSmall?.copyWith(
                    fontWeight: FontWeight.w700,
                  ),
                ),
                IconButton(
                  visualDensity: VisualDensity.compact,
                  icon: const Icon(Icons.add, size: 16),
                  onPressed: () => onChanged(value + step),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
