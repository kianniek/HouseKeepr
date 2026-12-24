import 'dart:convert';

import 'package:flutter/material.dart';

import '../models/body_measurement.dart';
import '../models/server_connection.dart';
import '../models/weigh_in.dart';
import '../state/analytics_service.dart';
import '../state/open_gym_controller.dart';
import 'progress_photos_screen.dart';
import 'widgets/line_chart_widget.dart';

const double _kLbsPerKg = 2.2046226218;
const String _kMetricsTagPrefix = '[[metrics:';
const String _kMetricsTagSuffix = ']]';

/// Converts a weight stored in kilograms to the user's display unit.
double kgToDisplayWeight(double kg, bool usePounds) =>
    usePounds ? kg * _kLbsPerKg : kg;

/// Converts a weight from the user's display unit back to kilograms.
double displayWeightToKg(double display, bool usePounds) =>
    usePounds ? display / _kLbsPerKg : display;

/// Extended body circumference metrics stored alongside [BodyMeasurement].
class ExtendedBodyMetrics {
  const ExtendedBodyMetrics({
    this.neckCm,
    this.shouldersCm,
    this.leftUpperArmCm,
    this.rightUpperArmCm,
    this.leftForearmCm,
    this.rightForearmCm,
    this.leftThighCm,
    this.rightThighCm,
    this.leftCalfCm,
    this.rightCalfCm,
    this.userNote,
  });

  final double? neckCm;
  final double? shouldersCm;
  final double? leftUpperArmCm;
  final double? rightUpperArmCm;
  final double? leftForearmCm;
  final double? rightForearmCm;
  final double? leftThighCm;
  final double? rightThighCm;
  final double? leftCalfCm;
  final double? rightCalfCm;
  final String? userNote;

  static ExtendedBodyMetrics fromMeasurement(BodyMeasurement m) {
    final raw = m.note ?? '';
    final start = raw.indexOf(_kMetricsTagPrefix);
    if (start < 0) {
      return ExtendedBodyMetrics(userNote: raw.isEmpty ? null : raw);
    }
    final end = raw.indexOf(
      _kMetricsTagSuffix,
      start + _kMetricsTagPrefix.length,
    );
    if (end < 0) {
      return ExtendedBodyMetrics(userNote: raw.isEmpty ? null : raw);
    }
    final jsonStr = raw.substring(start + _kMetricsTagPrefix.length, end);
    final before = raw.substring(0, start).trim();
    final after = raw.substring(end + _kMetricsTagSuffix.length).trim();
    final combinedNote = [before, after].where((s) => s.isNotEmpty).join(' ');
    try {
      final decoded = jsonDecode(jsonStr);
      if (decoded is Map<String, dynamic>) {
        double? numVal(String key) => (decoded[key] as num?)?.toDouble();
        return ExtendedBodyMetrics(
          neckCm: numVal('neck'),
          shouldersCm: numVal('shoulders'),
          leftUpperArmCm: numVal('lArm'),
          rightUpperArmCm: numVal('rArm'),
          leftForearmCm: numVal('lForearm'),
          rightForearmCm: numVal('rForearm'),
          leftThighCm: numVal('lThigh'),
          rightThighCm: numVal('rThigh'),
          leftCalfCm: numVal('lCalf'),
          rightCalfCm: numVal('rCalf'),
          userNote: combinedNote.isEmpty ? null : combinedNote,
        );
      }
    } catch (_) {}
    return ExtendedBodyMetrics(userNote: raw.isEmpty ? null : raw);
  }

  String? encodeWithNote() {
    final map = <String, double>{
      'neck': ?neckCm,
      'shoulders': ?shouldersCm,
      'lArm': ?leftUpperArmCm,
      'rArm': ?rightUpperArmCm,
      'lForearm': ?leftForearmCm,
      'rForearm': ?rightForearmCm,
      'lThigh': ?leftThighCm,
      'rThigh': ?rightThighCm,
      'lCalf': ?leftCalfCm,
      'rCalf': ?rightCalfCm,
    };
    final trimmedNote = userNote?.trim() ?? '';
    if (map.isEmpty) return trimmedNote.isEmpty ? null : trimmedNote;
    final tag = '$_kMetricsTagPrefix${jsonEncode(map)}$_kMetricsTagSuffix';
    return trimmedNote.isEmpty ? tag : '$trimmedNote $tag';
  }
}

String _formatIsoDate(DateTime dt) {
  final m = dt.month.toString().padLeft(2, '0');
  final d = dt.day.toString().padLeft(2, '0');
  return '${dt.year}-$m-$d';
}

double? _avgPair(double? a, double? b) {
  if (a != null && b != null) return (a + b) / 2.0;
  return a ?? b;
}

/// Full `Log body weight` bottom sheet with date/time picker, `-`/`+` stepper,
/// `−1`/`−0.5`/`+0.5`/`+1` chips, `1`–`300` slider, and recent weigh-ins with
/// Edit & Delete.
Future<void> showLogBodyWeightSheet(
  BuildContext context, {
  required OpenGymController controller,
  WeighIn? editing,
}) async {
  final usePounds = controller.preferences.usePounds;
  final unit = controller.preferences.weightUnit;
  final latestKg = controller.weighIns.isNotEmpty
      ? controller.weighIns.first.weightKg
      : 70.0;
  double currentDisplay = kgToDisplayWeight(
    editing?.weightKg ?? latestKg,
    usePounds,
  ).clamp(1.0, 300.0);
  DateTime selectedDate =
      (editing != null ? DateTime.tryParse(editing.date) : null) ??
      DateTime.now();
  TimeOfDay selectedTime = TimeOfDay.fromDateTime(DateTime.now());
  final noteCtrl = TextEditingController(text: editing?.note ?? '');

  try {
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      useSafeArea: true,
      builder: (sheetCtx) => StatefulBuilder(
        builder: (context, setSheetState) {
          final theme = Theme.of(context);
          final colorScheme = theme.colorScheme;
          final dateStr = _formatIsoDate(selectedDate);
          final timeStr = selectedTime.format(context);

          void adjust(double delta) {
            setSheetState(() {
              currentDisplay = ((currentDisplay + delta) * 10).round() / 10;
              currentDisplay = currentDisplay.clamp(1.0, 300.0);
            });
          }

          return DraggableScrollableSheet(
            expand: false,
            initialChildSize: 0.82,
            maxChildSize: 0.94,
            builder: (_, scrollCtrl) => AnimatedBuilder(
              animation: controller,
              builder: (context, _) => ListView(
                controller: scrollCtrl,
                padding: EdgeInsets.fromLTRB(
                  16,
                  0,
                  16,
                  24 + MediaQuery.of(context).viewInsets.bottom,
                ),
                children: <Widget>[
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        editing != null ? 'Edit weigh-in' : 'Log body weight',
                        style: theme.textTheme.titleLarge?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      FilledButton(
                        onPressed: () async {
                          final weightKg = displayWeightToKg(
                            currentDisplay,
                            usePounds,
                          );
                          final note = noteCtrl.text.trim();
                          final entry = editing != null
                              ? WeighIn(
                                  id: editing.id,
                                  date: dateStr,
                                  weightKg: weightKg,
                                  note: note.isEmpty ? null : note,
                                  source: editing.source,
                                  healthConnectId: editing.healthConnectId,
                                  updatedAt: DateTime.now()
                                      .toUtc()
                                      .toIso8601String(),
                                  isSynced: false,
                                )
                              : WeighIn.create(
                                  date: dateStr,
                                  weightKg: weightKg,
                                  note: note.isEmpty ? null : note,
                                );
                          await controller.saveWeighIn(entry);
                          if (sheetCtx.mounted) Navigator.of(sheetCtx).pop();
                        },
                        child: const Text('Save'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: <Widget>[
                      ActionChip(
                        avatar: const Icon(Icons.calendar_today, size: 16),
                        label: Text(dateStr),
                        onPressed: () async {
                          final picked = await showDatePicker(
                            context: context,
                            initialDate: selectedDate,
                            firstDate: DateTime(2000),
                            lastDate: DateTime.now().add(
                              const Duration(days: 365),
                            ),
                          );
                          if (picked != null) {
                            setSheetState(() => selectedDate = picked);
                          }
                        },
                      ),
                      const SizedBox(width: 8),
                      ActionChip(
                        avatar: const Icon(Icons.schedule, size: 16),
                        label: Text(timeStr),
                        onPressed: () async {
                          final picked = await showTimePicker(
                            context: context,
                            initialTime: selectedTime,
                          );
                          if (picked != null) {
                            setSheetState(() => selectedTime = picked);
                          }
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: <Widget>[
                      IconButton.filledTonal(
                        onPressed: () => adjust(-0.1),
                        icon: const Icon(Icons.remove),
                      ),
                      const SizedBox(width: 16),
                      Text(
                        '${currentDisplay.toStringAsFixed(1)} $unit',
                        style: theme.textTheme.headlineMedium?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(width: 16),
                      IconButton.filledTonal(
                        onPressed: () => adjust(0.1),
                        icon: const Icon(Icons.add),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    alignment: WrapAlignment.center,
                    spacing: 8,
                    children: <double>[-1.0, -0.5, 0.5, 1.0].map((d) {
                      final label = d > 0
                          ? '+${d % 1 == 0 ? d.toInt() : d}'
                          : '−${d.abs() % 1 == 0 ? d.abs().toInt() : d.abs()}';
                      return ActionChip(
                        label: Text(label),
                        onPressed: () => adjust(d),
                      );
                    }).toList(),
                  ),
                  const SizedBox(height: 8),
                  Slider(
                    value: currentDisplay.clamp(1.0, 300.0),
                    min: 1.0,
                    max: 300.0,
                    divisions: 2990,
                    label: '${currentDisplay.toStringAsFixed(1)} $unit',
                    onChanged: (v) => setSheetState(
                      () => currentDisplay = (v * 10).round() / 10,
                    ),
                  ),
                  const SizedBox(height: 8),
                  TextField(
                    controller: noteCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Note (optional)',
                      border: OutlineInputBorder(),
                    ),
                  ),
                  if (editing == null &&
                      controller.weighIns.isNotEmpty) ...<Widget>[
                    const SizedBox(height: 20),
                    Text(
                      'Recent weigh-ins',
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                    const SizedBox(height: 8),
                    ...controller.weighIns.take(5).map((w) {
                      final disp = kgToDisplayWeight(w.weightKg, usePounds);
                      return Card(
                        margin: const EdgeInsets.only(bottom: 6),
                        child: ListTile(
                          dense: true,
                          title: Text('${disp.toStringAsFixed(1)} $unit'),
                          subtitle: Text(
                            w.note != null ? '${w.date} • ${w.note}' : w.date,
                          ),
                          trailing: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: <Widget>[
                              IconButton(
                                tooltip: 'Edit',
                                icon: const Icon(Icons.edit_outlined, size: 18),
                                onPressed: () {
                                  Navigator.of(sheetCtx).pop();
                                  showLogBodyWeightSheet(
                                    context,
                                    controller: controller,
                                    editing: w,
                                  );
                                },
                              ),
                              IconButton(
                                tooltip: 'Delete',
                                icon: const Icon(
                                  Icons.delete_outline,
                                  size: 18,
                                ),
                                onPressed: () => controller.deleteWeighIn(w.id),
                              ),
                            ],
                          ),
                        ),
                      );
                    }),
                  ],
                ],
              ),
            ),
          );
        },
      ),
    );
  } finally {
    noteCtrl.dispose();
  }
}

/// Target weight dialog with `0.1` stepper, quick-adjust chips, `1`–`300` slider,
/// and `Remove goal`.
Future<void> showTargetWeightDialog(
  BuildContext context, {
  required OpenGymController controller,
}) async {
  final prefs = controller.preferences;
  final usePounds = prefs.usePounds;
  final unit = prefs.weightUnit;
  final initialKg =
      prefs.goalWeightKg ??
      (controller.weighIns.isNotEmpty
          ? controller.weighIns.first.weightKg
          : 70.0);
  double targetDisplay = kgToDisplayWeight(
    initialKg,
    usePounds,
  ).clamp(1.0, 300.0);

  await showDialog<void>(
    context: context,
    builder: (dialogCtx) => StatefulBuilder(
      builder: (context, setDialogState) {
        final theme = Theme.of(context);
        void adjust(double delta) {
          setDialogState(() {
            targetDisplay = ((targetDisplay + delta) * 10).round() / 10;
            targetDisplay = targetDisplay.clamp(1.0, 300.0);
          });
        }

        return AlertDialog(
          title: const Text('Target weight'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  IconButton.filledTonal(
                    onPressed: () => adjust(-0.1),
                    icon: const Icon(Icons.remove),
                  ),
                  const SizedBox(width: 12),
                  Text(
                    '${targetDisplay.toStringAsFixed(1)} $unit',
                    style: theme.textTheme.headlineSmall?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  const SizedBox(width: 12),
                  IconButton.filledTonal(
                    onPressed: () => adjust(0.1),
                    icon: const Icon(Icons.add),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                children: <double>[-5.0, -1.0, 1.0, 5.0].map((d) {
                  final label = d > 0 ? '+${d.toInt()}' : '−${d.abs().toInt()}';
                  return ActionChip(
                    label: Text(label),
                    onPressed: () => adjust(d),
                  );
                }).toList(),
              ),
              Slider(
                value: targetDisplay.clamp(1.0, 300.0),
                min: 1.0,
                max: 300.0,
                divisions: 2990,
                label: '${targetDisplay.toStringAsFixed(1)} $unit',
                onChanged: (v) =>
                    setDialogState(() => targetDisplay = (v * 10).round() / 10),
              ),
            ],
          ),
          actions: <Widget>[
            if (prefs.goalWeightKg != null)
              TextButton(
                onPressed: () async {
                  final json = prefs.toJson()..remove('goalWeightKg');
                  await controller.savePreferences(
                    OpenGymPreferences.fromJson(json),
                  );
                  if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
                },
                child: const Text('Remove goal'),
              ),
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final goalKg = displayWeightToKg(targetDisplay, usePounds);
                await controller.savePreferences(
                  prefs.copyWith(goalWeightKg: goalKg),
                );
                if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    ),
  );
}

/// Weekly rate dialog for setting target weekly weight change rate.
Future<void> showWeeklyRateDialog(
  BuildContext context, {
  required OpenGymController controller,
}) async {
  final prefs = controller.preferences;
  final usePounds = prefs.usePounds;
  final unit = prefs.weightUnit;
  final storedRateKg =
      (prefs.liveWidgetConfig['weeklyWeightRateKg'] as num?)?.toDouble() ??
      -0.5;
  double rateDisplay = kgToDisplayWeight(
    storedRateKg,
    usePounds,
  ).clamp(-3.0, 3.0);

  await showDialog<void>(
    context: context,
    builder: (dialogCtx) => StatefulBuilder(
      builder: (context, setDialogState) {
        final theme = Theme.of(context);
        final sign = rateDisplay > 0 ? '+' : '';
        return AlertDialog(
          title: const Text('Weekly rate'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                '$sign${rateDisplay.toStringAsFixed(2)} $unit / week',
                style: theme.textTheme.headlineSmall?.copyWith(
                  fontWeight: FontWeight.w700,
                ),
              ),
              const SizedBox(height: 8),
              Wrap(
                alignment: WrapAlignment.center,
                spacing: 6,
                children: <double>[-0.5, -0.25, 0.0, 0.25, 0.5].map((r) {
                  return ChoiceChip(
                    label: Text('${r > 0 ? '+' : ''}$r'),
                    selected: (rateDisplay - r).abs() < 0.05,
                    onSelected: (_) => setDialogState(() => rateDisplay = r),
                  );
                }).toList(),
              ),
              Slider(
                value: rateDisplay.clamp(-3.0, 3.0),
                min: -3.0,
                max: 3.0,
                divisions: 60,
                label: '$sign${rateDisplay.toStringAsFixed(2)} $unit/wk',
                onChanged: (v) =>
                    setDialogState(() => rateDisplay = (v * 20).round() / 20),
              ),
            ],
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogCtx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final rateKg = displayWeightToKg(rateDisplay, usePounds);
                final nextConfig = Map<String, dynamic>.from(
                  prefs.liveWidgetConfig,
                )..['weeklyWeightRateKg'] = rateKg;
                await controller.savePreferences(
                  prefs.copyWith(liveWidgetConfig: nextConfig),
                );
                if (dialogCtx.mounted) Navigator.of(dialogCtx).pop();
              },
              child: const Text('Save'),
            ),
          ],
        );
      },
    ),
  );
}

/// `All weigh-ins` modal showing full chart, weekly averages, and weigh-in list.
Future<void> showAllWeighInsModal(
  BuildContext context, {
  required OpenGymController controller,
}) {
  return showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (sheetCtx) => AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final theme = Theme.of(context);
        final colorScheme = theme.colorScheme;
        final prefs = controller.preferences;
        final usePounds = prefs.usePounds;
        final unit = prefs.weightUnit;
        final weighIns = controller.weighIns;
        final chartValues = weighIns.reversed
            .map((w) => kgToDisplayWeight(w.weightKg, usePounds))
            .toList();
        final goalDisplay = prefs.goalWeightKg != null
            ? kgToDisplayWeight(prefs.goalWeightKg!, usePounds)
            : null;

        // Compute weekly averages grouped by weekStartsOn.
        final byWeek = <String, List<double>>{};
        for (final w in weighIns) {
          final dt = DateTime.tryParse(w.date);
          if (dt == null) continue;
          final key = OpenGymAnalyticsService.weekKeyFor(
            dt,
            weekStartsOn: prefs.weekStartsOn,
          );
          byWeek
              .putIfAbsent(key, () => <double>[])
              .add(kgToDisplayWeight(w.weightKg, usePounds));
        }
        final weekEntries = byWeek.entries.toList()
          ..sort((a, b) => b.key.compareTo(a.key));

        return DraggableScrollableSheet(
          expand: false,
          initialChildSize: 0.88,
          maxChildSize: 0.96,
          builder: (_, scrollCtrl) => ListView(
            controller: scrollCtrl,
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            children: <Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    'All weigh-ins',
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                  FilledButton.tonalIcon(
                    onPressed: () =>
                        showLogBodyWeightSheet(context, controller: controller),
                    icon: const Icon(Icons.add, size: 18),
                    label: const Text('Log'),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: OpenGymLineChart(
                    values: chartValues,
                    goalValue: goalDisplay,
                    height: 180,
                  ),
                ),
              ),
              if (weekEntries.isNotEmpty) ...<Widget>[
                const SizedBox(height: 16),
                Text(
                  'Weekly averages',
                  style: theme.textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 8),
                ...weekEntries.take(8).map((entry) {
                  final avg =
                      entry.value.reduce((a, b) => a + b) / entry.value.length;
                  return Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      dense: true,
                      title: Text('Week of ${entry.key}'),
                      subtitle: Text('${entry.value.length} weigh-in(s)'),
                      trailing: Text(
                        '${avg.toStringAsFixed(1)} $unit',
                        style: theme.textTheme.titleSmall?.copyWith(
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  );
                }),
              ],
              const SizedBox(height: 16),
              Text(
                'History (${weighIns.length})',
                style: theme.textTheme.titleMedium?.copyWith(
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 8),
              if (weighIns.isEmpty)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Text(
                      'No weigh-ins logged yet.',
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: colorScheme.onSurfaceVariant,
                      ),
                    ),
                  ),
                )
              else
                ...weighIns.map((w) {
                  final disp = kgToDisplayWeight(w.weightKg, usePounds);
                  return Card(
                    margin: const EdgeInsets.only(bottom: 6),
                    child: ListTile(
                      title: Text('${disp.toStringAsFixed(1)} $unit'),
                      subtitle: Text(
                        w.note != null ? '${w.date} • ${w.note}' : w.date,
                      ),
                      trailing: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: <Widget>[
                          IconButton(
                            icon: const Icon(Icons.edit_outlined),
                            onPressed: () => showLogBodyWeightSheet(
                              context,
                              controller: controller,
                              editing: w,
                            ),
                          ),
                          IconButton(
                            icon: const Icon(Icons.delete_outline),
                            onPressed: () => controller.deleteWeighIn(w.id),
                          ),
                        ],
                      ),
                    ),
                  );
                }),
            ],
          ),
        );
      },
    ),
  );
}

/// Local-first bodyweight weigh-ins and body measurements screen.
class MeasurementsScreen extends StatelessWidget {
  const MeasurementsScreen({super.key, required this.controller});

  final OpenGymController controller;

  Future<void> _addOrEditMeasurement(
    BuildContext context, {
    BodyMeasurement? editing,
  }) async {
    final ext = editing != null
        ? ExtendedBodyMetrics.fromMeasurement(editing)
        : const ExtendedBodyMetrics();
    DateTime selectedDate =
        (editing != null ? DateTime.tryParse(editing.date) : null) ??
        DateTime.now();

    String fmt(double? v) => v != null ? v.toString() : '';
    String fmtInt(int? v) => v != null ? v.toString() : '';

    final neckCtrl = TextEditingController(text: fmt(ext.neckCm));
    final shouldersCtrl = TextEditingController(text: fmt(ext.shouldersCm));
    final chestCtrl = TextEditingController(text: fmt(editing?.chestCm));
    final waistCtrl = TextEditingController(text: fmt(editing?.waistCm));
    final hipsCtrl = TextEditingController(text: fmt(editing?.hipsCm));
    final lArmCtrl = TextEditingController(
      text: fmt(ext.leftUpperArmCm ?? editing?.armsCm),
    );
    final rArmCtrl = TextEditingController(
      text: fmt(ext.rightUpperArmCm ?? editing?.armsCm),
    );
    final lForearmCtrl = TextEditingController(text: fmt(ext.leftForearmCm));
    final rForearmCtrl = TextEditingController(text: fmt(ext.rightForearmCm));
    final lThighCtrl = TextEditingController(
      text: fmt(ext.leftThighCm ?? editing?.thighsCm),
    );
    final rThighCtrl = TextEditingController(
      text: fmt(ext.rightThighCm ?? editing?.thighsCm),
    );
    final lCalfCtrl = TextEditingController(
      text: fmt(ext.leftCalfCm ?? editing?.calvesCm),
    );
    final rCalfCtrl = TextEditingController(
      text: fmt(ext.rightCalfCm ?? editing?.calvesCm),
    );
    final bfCtrl = TextEditingController(text: fmt(editing?.bodyFatPct));
    final bpSysCtrl = TextEditingController(text: fmtInt(editing?.bpSys));
    final bpDiaCtrl = TextEditingController(text: fmtInt(editing?.bpDia));
    final pulseCtrl = TextEditingController(text: fmtInt(editing?.pulse));
    final noteCtrl = TextEditingController(text: ext.userNote ?? '');

    Widget numField(TextEditingController c, String label) {
      return TextField(
        controller: c,
        keyboardType: const TextInputType.numberWithOptions(decimal: true),
        decoration: InputDecoration(
          labelText: label,
          border: const OutlineInputBorder(),
        ),
      );
    }

    Widget pairRow(
      TextEditingController left,
      String leftLabel,
      TextEditingController right,
      String rightLabel,
    ) {
      return Row(
        children: <Widget>[
          Expanded(child: numField(left, leftLabel)),
          const SizedBox(width: 8),
          Expanded(child: numField(right, rightLabel)),
        ],
      );
    }

    final saved = await showDialog<BodyMeasurement>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setDialogState) => AlertDialog(
          title: Text(
            editing != null ? 'Edit Measurements' : 'Log Measurements',
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Align(
                  alignment: Alignment.centerLeft,
                  child: ActionChip(
                    avatar: const Icon(Icons.calendar_today, size: 16),
                    label: Text('Date: ${_formatIsoDate(selectedDate)}'),
                    onPressed: () async {
                      final picked = await showDatePicker(
                        context: context,
                        initialDate: selectedDate,
                        firstDate: DateTime(2000),
                        lastDate: DateTime.now().add(const Duration(days: 365)),
                      );
                      if (picked != null) {
                        setDialogState(() => selectedDate = picked);
                      }
                    },
                  ),
                ),
                const SizedBox(height: 10),
                pairRow(neckCtrl, 'Neck (cm)', shouldersCtrl, 'Shoulders (cm)'),
                const SizedBox(height: 10),
                pairRow(chestCtrl, 'Chest (cm)', waistCtrl, 'Waist (cm)'),
                const SizedBox(height: 10),
                pairRow(
                  lArmCtrl,
                  'L upper arm (cm)',
                  rArmCtrl,
                  'R upper arm (cm)',
                ),
                const SizedBox(height: 10),
                pairRow(
                  lForearmCtrl,
                  'L forearm (cm)',
                  rForearmCtrl,
                  'R forearm (cm)',
                ),
                const SizedBox(height: 10),
                pairRow(lThighCtrl, 'L thigh (cm)', rThighCtrl, 'R thigh (cm)'),
                const SizedBox(height: 10),
                pairRow(lCalfCtrl, 'L calf (cm)', rCalfCtrl, 'R calf (cm)'),
                const SizedBox(height: 10),
                numField(hipsCtrl, 'Hips (cm)'),
                const SizedBox(height: 8),
                ExpansionTile(
                  tilePadding: EdgeInsets.zero,
                  title: const Text('Body Fat, BP & Pulse'),
                  children: <Widget>[
                    const SizedBox(height: 6),
                    numField(bfCtrl, 'Body Fat (%)'),
                    const SizedBox(height: 10),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: TextField(
                            controller: bpSysCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'BP Sys',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: TextField(
                            controller: bpDiaCtrl,
                            keyboardType: TextInputType.number,
                            decoration: const InputDecoration(
                              labelText: 'BP Dia',
                              border: OutlineInputBorder(),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: pulseCtrl,
                      keyboardType: TextInputType.number,
                      decoration: const InputDecoration(
                        labelText: 'Resting Pulse (bpm)',
                        border: OutlineInputBorder(),
                      ),
                    ),
                    const SizedBox(height: 10),
                    TextField(
                      controller: noteCtrl,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Note',
                        border: OutlineInputBorder(),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          actions: <Widget>[
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                double? parse(TextEditingController c) =>
                    double.tryParse(c.text.trim().replaceAll(',', '.'));
                int? parseInt(TextEditingController c) =>
                    int.tryParse(c.text.trim());
                final neck = parse(neckCtrl);
                final shoulders = parse(shouldersCtrl);
                final chest = parse(chestCtrl);
                final waist = parse(waistCtrl);
                final hips = parse(hipsCtrl);
                final lArm = parse(lArmCtrl);
                final rArm = parse(rArmCtrl);
                final lForearm = parse(lForearmCtrl);
                final rForearm = parse(rForearmCtrl);
                final lThigh = parse(lThighCtrl);
                final rThigh = parse(rThighCtrl);
                final lCalf = parse(lCalfCtrl);
                final rCalf = parse(rCalfCtrl);
                final bf = parse(bfCtrl);
                final bpSys = parseInt(bpSysCtrl);
                final bpDia = parseInt(bpDiaCtrl);
                final pulse = parseInt(pulseCtrl);
                final note = noteCtrl.text.trim();

                if (neck == null &&
                    shoulders == null &&
                    chest == null &&
                    waist == null &&
                    hips == null &&
                    lArm == null &&
                    rArm == null &&
                    lForearm == null &&
                    rForearm == null &&
                    lThigh == null &&
                    rThigh == null &&
                    lCalf == null &&
                    rCalf == null &&
                    bf == null &&
                    bpSys == null &&
                    bpDia == null &&
                    pulse == null &&
                    note.isEmpty) {
                  return;
                }

                final encodedNote = ExtendedBodyMetrics(
                  neckCm: neck,
                  shouldersCm: shoulders,
                  leftUpperArmCm: lArm,
                  rightUpperArmCm: rArm,
                  leftForearmCm: lForearm,
                  rightForearmCm: rForearm,
                  leftThighCm: lThigh,
                  rightThighCm: rThigh,
                  leftCalfCm: lCalf,
                  rightCalfCm: rCalf,
                  userNote: note.isEmpty ? null : note,
                ).encodeWithNote();

                final dateStr = _formatIsoDate(selectedDate);
                final arms = _avgPair(lArm, rArm);
                final thighs = _avgPair(lThigh, rThigh);
                final calves = _avgPair(lCalf, rCalf);

                Navigator.of(dialogContext).pop(
                  editing != null
                      ? BodyMeasurement(
                          id: editing.id,
                          date: dateStr,
                          bodyFatPct: bf,
                          chestCm: chest,
                          waistCm: waist,
                          hipsCm: hips,
                          armsCm: arms,
                          thighsCm: thighs,
                          calvesCm: calves,
                          bpSys: bpSys,
                          bpDia: bpDia,
                          pulse: pulse,
                          note: encodedNote,
                          source: editing.source,
                          healthConnectId: editing.healthConnectId,
                          updatedAt: DateTime.now().toUtc().toIso8601String(),
                          isSynced: false,
                        )
                      : BodyMeasurement.create(
                          date: dateStr,
                          bodyFatPct: bf,
                          chestCm: chest,
                          waistCm: waist,
                          hipsCm: hips,
                          armsCm: arms,
                          thighsCm: thighs,
                          calvesCm: calves,
                          bpSys: bpSys,
                          bpDia: bpDia,
                          pulse: pulse,
                          note: encodedNote,
                        ),
                );
              },
              child: const Text('Save'),
            ),
          ],
        ),
      ),
    );
    if (saved != null) {
      await controller.saveMeasurement(saved);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final weighIns = controller.weighIns;
        final measurements = controller.measurements;
        final usePounds = controller.preferences.usePounds;
        final unit = controller.preferences.weightUnit;

        return ListView(
          padding: const EdgeInsets.all(16),
          children: <Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: FilledButton.icon(
                    onPressed: () =>
                        showLogBodyWeightSheet(context, controller: controller),
                    icon: const Icon(Icons.monitor_weight_outlined),
                    label: const Text('Log Weight'),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton.tonalIcon(
                    onPressed: () => _addOrEditMeasurement(context),
                    icon: const Icon(Icons.straighten),
                    label: const Text('Measurements'),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            OutlinedButton.icon(
              onPressed: () => Navigator.of(context).push<void>(
                MaterialPageRoute<void>(
                  builder: (_) => ProgressPhotosScreen(controller: controller),
                ),
              ),
              icon: const Icon(Icons.photo_library_outlined),
              label: Text(
                'Progress Photos (${controller.progressPhotos.length})',
              ),
            ),
            const SizedBox(height: 20),
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text('Weigh-Ins', style: theme.textTheme.titleMedium),
                if (weighIns.isNotEmpty)
                  TextButton(
                    onPressed: () =>
                        showAllWeighInsModal(context, controller: controller),
                    child: const Text('Chart & averages'),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            if (weighIns.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'No weigh-ins logged yet.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              ...weighIns.map((w) {
                final disp = kgToDisplayWeight(w.weightKg, usePounds);
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text('${disp.toStringAsFixed(1)} $unit'),
                    subtitle: Text(
                      w.note != null ? '${w.date} • ${w.note}' : w.date,
                    ),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        IconButton(
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () => showLogBodyWeightSheet(
                            context,
                            controller: controller,
                            editing: w,
                          ),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => controller.deleteWeighIn(w.id),
                        ),
                      ],
                    ),
                  ),
                );
              }),
            const SizedBox(height: 16),
            Text('Body Measurements', style: theme.textTheme.titleMedium),
            const SizedBox(height: 8),
            if (measurements.isEmpty)
              Card(
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Text(
                    'No body measurements logged yet.',
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: colorScheme.onSurfaceVariant,
                    ),
                  ),
                ),
              )
            else
              ...measurements.map((m) {
                final ext = ExtendedBodyMetrics.fromMeasurement(m);
                final parts = <String>[
                  if (ext.neckCm != null) 'Neck ${ext.neckCm} cm',
                  if (ext.shouldersCm != null)
                    'Shoulders ${ext.shouldersCm} cm',
                  if (m.chestCm != null) 'Chest ${m.chestCm} cm',
                  if (m.waistCm != null) 'Waist ${m.waistCm} cm',
                  if (m.hipsCm != null) 'Hips ${m.hipsCm} cm',
                  if (ext.leftUpperArmCm != null || ext.rightUpperArmCm != null)
                    'Arms ${ext.leftUpperArmCm ?? '—'}/${ext.rightUpperArmCm ?? '—'} cm'
                  else if (m.armsCm != null)
                    'Arms ${m.armsCm} cm',
                  if (ext.leftForearmCm != null || ext.rightForearmCm != null)
                    'Forearms ${ext.leftForearmCm ?? '—'}/${ext.rightForearmCm ?? '—'} cm',
                  if (ext.leftThighCm != null || ext.rightThighCm != null)
                    'Thighs ${ext.leftThighCm ?? '—'}/${ext.rightThighCm ?? '—'} cm'
                  else if (m.thighsCm != null)
                    'Thighs ${m.thighsCm} cm',
                  if (ext.leftCalfCm != null || ext.rightCalfCm != null)
                    'Calves ${ext.leftCalfCm ?? '—'}/${ext.rightCalfCm ?? '—'} cm'
                  else if (m.calvesCm != null)
                    'Calves ${m.calvesCm} cm',
                  if (m.bodyFatPct != null) 'BF ${m.bodyFatPct}%',
                  if (m.bpSys != null && m.bpDia != null)
                    'BP ${m.bpSys}/${m.bpDia}',
                  if (m.pulse != null) 'Pulse ${m.pulse} bpm',
                  if (ext.userNote != null && ext.userNote!.isNotEmpty)
                    ext.userNote!,
                ];
                return Card(
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(m.date),
                    subtitle: Text(parts.join(' • ')),
                    trailing: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        IconButton(
                          icon: const Icon(Icons.edit_outlined),
                          onPressed: () =>
                              _addOrEditMeasurement(context, editing: m),
                        ),
                        IconButton(
                          icon: const Icon(Icons.delete_outline),
                          onPressed: () => controller.deleteMeasurement(m.id),
                        ),
                      ],
                    ),
                  ),
                );
              }),
          ],
        );
      },
    );
  }
}
