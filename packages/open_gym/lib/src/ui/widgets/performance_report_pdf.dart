import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:health_keepr/health_keepr.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';

import '../../models/workout_log.dart';
import '../../state/open_gym_controller.dart';

enum ReportRangePreset { sevenDays, fourWeeks, threeMonths, custom }

/// Generates and previews/prints OpenGym performance & single-workout PDF reports
/// using `pdf` and `printing`.
class PerformanceReportPdf {
  const PerformanceReportPdf._();

  static String _fmtDate(DateTime dt) {
    final l = dt.toLocal();
    return '${l.year}-${l.month.toString().padLeft(2, '0')}-${l.day.toString().padLeft(2, '0')}';
  }

  /// Opens a range selector (`7 days` | `4 weeks` | `3 months` | `Custom`)
  /// and launches the PDF preview/print/share sheet.
  static Future<void> showRangeDialog(
    BuildContext context,
    OpenGymController controller,
  ) async {
    var preset = ReportRangePreset.fourWeeks;
    final now = DateTime.now();
    var customStart = now.subtract(const Duration(days: 30));
    var customEnd = now;

    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogCtx) => StatefulBuilder(
        builder: (dialogCtx, setState) {
          return AlertDialog(
            title: const Text('Performance Report (PDF)'),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                const Text('Choose report range:'),
                const SizedBox(height: 10),
                SegmentedButton<ReportRangePreset>(
                  segments: const <ButtonSegment<ReportRangePreset>>[
                    ButtonSegment<ReportRangePreset>(
                      value: ReportRangePreset.sevenDays,
                      label: Text('7 days'),
                    ),
                    ButtonSegment<ReportRangePreset>(
                      value: ReportRangePreset.fourWeeks,
                      label: Text('4 weeks'),
                    ),
                    ButtonSegment<ReportRangePreset>(
                      value: ReportRangePreset.threeMonths,
                      label: Text('3 months'),
                    ),
                    ButtonSegment<ReportRangePreset>(
                      value: ReportRangePreset.custom,
                      label: Text('Custom'),
                    ),
                  ],
                  selected: <ReportRangePreset>{preset},
                  onSelectionChanged: (s) => setState(() => preset = s.first),
                ),
                if (preset == ReportRangePreset.custom) ...<Widget>[
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: dialogCtx,
                              initialDate: customStart,
                              firstDate: DateTime(2015),
                              lastDate: customEnd,
                            );
                            if (picked != null) {
                              setState(() => customStart = picked);
                            }
                          },
                          child: Text('From ${_fmtDate(customStart)}'),
                        ),
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () async {
                            final picked = await showDatePicker(
                              context: dialogCtx,
                              initialDate: customEnd,
                              firstDate: customStart,
                              lastDate: now.add(const Duration(days: 1)),
                            );
                            if (picked != null) {
                              setState(() => customEnd = picked);
                            }
                          },
                          child: Text('To ${_fmtDate(customEnd)}'),
                        ),
                      ),
                    ],
                  ),
                ],
              ],
            ),
            actions: <Widget>[
              TextButton(
                onPressed: () => Navigator.of(dialogCtx).pop(false),
                child: const Text('Cancel'),
              ),
              FilledButton.icon(
                onPressed: () => Navigator.of(dialogCtx).pop(true),
                icon: const Icon(Icons.picture_as_pdf_outlined),
                label: const Text('Generate PDF'),
              ),
            ],
          );
        },
      ),
    );

    if (confirmed != true) return;

    final DateTime start;
    final DateTime end;
    switch (preset) {
      case ReportRangePreset.sevenDays:
        end = now;
        start = now.subtract(const Duration(days: 7));
      case ReportRangePreset.fourWeeks:
        end = now;
        start = now.subtract(const Duration(days: 28));
      case ReportRangePreset.threeMonths:
        end = now;
        start = now.subtract(const Duration(days: 90));
      case ReportRangePreset.custom:
        start = DateTime(customStart.year, customStart.month, customStart.day);
        end = DateTime(
          customEnd.year,
          customEnd.month,
          customEnd.day,
          23,
          59,
          59,
        );
    }

    final bytes = await buildRangeReportBytes(
      controller: controller,
      start: start,
      end: end,
    );
    await Printing.layoutPdf(
      name: 'OpenGym_Report_${_fmtDate(start)}_to_${_fmtDate(end)}.pdf',
      onLayout: (_) async => bytes,
    );
  }

  static Future<Uint8List> buildRangeReportBytes({
    required OpenGymController controller,
    required DateTime start,
    required DateTime end,
  }) async {
    final unit = controller.preferences.weightUnit;
    final logs = controller.history.where((log) {
      final dt = DateTime.tryParse(log.startedAt)?.toLocal();
      if (dt == null) return false;
      return !dt.isBefore(start) && !dt.isAfter(end);
    }).toList();

    final totalVolume = logs.fold<double>(0, (s, w) => s + w.totalVolume);
    final totalSets = logs.fold<int>(0, (s, w) => s + w.completedSetsCount);
    final totalHours =
        logs.fold<int>(0, (s, w) => s + w.durationSeconds) / 3600.0;
    final prs = controller.allPersonalRecords.take(8).toList();
    final streak = controller.weeklyStreak;

    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (pw.Context ctx) => <pw.Widget>[
          pw.Header(
            level: 0,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: <pw.Widget>[
                pw.Text(
                  '${OpenGymStrings.moduleName} Performance Report',
                  style: pw.TextStyle(
                    fontSize: 22,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.SizedBox(height: 4),
                pw.Text(
                  'Period: ${_fmtDate(start)} to ${_fmtDate(end)}',
                  style: const pw.TextStyle(
                    fontSize: 11,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
            ),
          ),
          pw.SizedBox(height: 8),
          pw.Container(
            padding: const pw.EdgeInsets.all(12),
            decoration: pw.BoxDecoration(
              border: pw.Border.all(color: PdfColors.grey400),
              borderRadius: pw.BorderRadius.circular(6),
            ),
            child: pw.Row(
              mainAxisAlignment: pw.MainAxisAlignment.spaceBetween,
              children: <pw.Widget>[
                _pdfStat('Workouts', '${logs.length}'),
                _pdfStat('Sets', '$totalSets'),
                _pdfStat('Volume', '${totalVolume.toStringAsFixed(0)} $unit'),
                _pdfStat('Time', '${totalHours.toStringAsFixed(1)} h'),
                _pdfStat('Streak', '${streak.currentWeeks}w'),
              ],
            ),
          ),
          if (prs.isNotEmpty) ...<pw.Widget>[
            pw.SizedBox(height: 16),
            pw.Text(
              'Personal Records',
              style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 6),
            pw.TableHelper.fromTextArray(
              headers: <String>['Exercise', 'Best Weight', 'Est. 1RM'],
              data: prs
                  .map(
                    (pr) => <String>[
                      pr.exerciseName,
                      '${pr.bestWeight.toStringAsFixed(1)} $unit',
                      '${pr.bestE1RM.toStringAsFixed(1)} $unit',
                    ],
                  )
                  .toList(),
            ),
          ],
          pw.SizedBox(height: 16),
          pw.Text(
            'Sessions (${logs.length})',
            style: pw.TextStyle(fontSize: 14, fontWeight: pw.FontWeight.bold),
          ),
          pw.SizedBox(height: 6),
          if (logs.isEmpty)
            pw.Text('No workouts logged in this period.')
          else
            pw.TableHelper.fromTextArray(
              headers: <String>[
                'Date',
                'Workout',
                'Duration',
                'Sets',
                'Volume',
              ],
              data: logs.map((w) {
                final dt = DateTime.tryParse(w.startedAt)?.toLocal();
                return <String>[
                  dt != null ? _fmtDate(dt) : w.startedAt,
                  w.title,
                  '${(w.durationSeconds / 60).round()} min',
                  '${w.completedSetsCount}',
                  '${w.totalVolume.toStringAsFixed(0)} $unit',
                ];
              }).toList(),
            ),
        ],
      ),
    );
    return doc.save();
  }

  /// Exports a single [WorkoutLog] as a PDF via `printing`.
  static Future<void> shareSingleWorkoutPdf(
    WorkoutLog log, {
    required String unit,
  }) async {
    final dt = DateTime.tryParse(log.startedAt)?.toLocal();
    final dateStr = dt != null ? _fmtDate(dt) : log.startedAt;
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (_) => <pw.Widget>[
          pw.Header(
            level: 0,
            child: pw.Column(
              crossAxisAlignment: pw.CrossAxisAlignment.start,
              children: <pw.Widget>[
                pw.Text(
                  log.title,
                  style: pw.TextStyle(
                    fontSize: 20,
                    fontWeight: pw.FontWeight.bold,
                  ),
                ),
                pw.Text(
                  '$dateStr • ${(log.durationSeconds / 60).round()} min • '
                  '${log.completedSetsCount} sets • '
                  '${log.totalVolume.toStringAsFixed(0)} $unit',
                  style: const pw.TextStyle(
                    fontSize: 11,
                    color: PdfColors.grey700,
                  ),
                ),
              ],
            ),
          ),
          if (log.notes != null && log.notes!.trim().isNotEmpty) ...<pw.Widget>[
            pw.Text(
              'Note: ${log.notes!.trim()}',
              style: const pw.TextStyle(fontSize: 11),
            ),
            pw.SizedBox(height: 10),
          ],
          for (final entry in log.entries) ...<pw.Widget>[
            pw.Text(
              entry.exerciseName,
              style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
            ),
            pw.SizedBox(height: 4),
            for (var i = 0; i < entry.sets.length; i++)
              if (entry.sets[i].isCompleted) ...<pw.Widget>[
                pw.Text(
                  '  Set ${i + 1}: ${entry.sets[i].weight} $unit x ${entry.sets[i].reps} reps'
                  '${entry.sets[i].isWarmup ? ' (Warm-up)' : ''}',
                  style: const pw.TextStyle(fontSize: 10),
                ),
                for (var d = 0; d < entry.sets[i].drops.length; d++)
                  pw.Text(
                    '    Drop ${d + 1}: ${entry.sets[i].drops[d].weight} $unit x ${entry.sets[i].drops[d].reps} reps',
                    style: const pw.TextStyle(
                      fontSize: 9,
                      color: PdfColors.grey700,
                    ),
                  ),
                for (var c = 0; c < entry.sets[i].clusters.length; c++)
                  pw.Text(
                    '    Burst ${c + 1}: ${entry.sets[i].clusters[c].reps} reps (${entry.sets[i].clusters[c].restSeconds}s rest)',
                    style: const pw.TextStyle(
                      fontSize: 9,
                      color: PdfColors.grey700,
                    ),
                  ),
              ],
            pw.SizedBox(height: 8),
          ],
        ],
      ),
    );
    final bytes = await doc.save();
    await Printing.layoutPdf(
      name: '${log.title.replaceAll(' ', '_')}_$dateStr.pdf',
      onLayout: (_) async => bytes,
    );
  }

  static pw.Widget _pdfStat(String label, String value) {
    return pw.Column(
      crossAxisAlignment: pw.CrossAxisAlignment.start,
      children: <pw.Widget>[
        pw.Text(
          label,
          style: const pw.TextStyle(fontSize: 9, color: PdfColors.grey700),
        ),
        pw.SizedBox(height: 2),
        pw.Text(
          value,
          style: pw.TextStyle(fontSize: 13, fontWeight: pw.FontWeight.bold),
        ),
      ],
    );
  }
}
