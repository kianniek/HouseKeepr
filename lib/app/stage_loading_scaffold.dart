import 'dart:async';

import 'package:flutter/material.dart';

/// Shared stage-progress tracker for startup and household initialization.
/// Escalates from spinner (0–2s) to `'Loading...'` (2–5s) to the current stage
/// label (5s+) and records a timestamped log viewable on tap.
class StageProgressController extends ChangeNotifier {
  Timer? _shortTimer;
  Timer? _longTimer;
  String? stageLabel;
  bool showGeneric = false;
  bool showDetailed = false;
  final List<String> log = [];

  void start() {
    _shortTimer?.cancel();
    _longTimer?.cancel();
    stageLabel = null;
    showGeneric = false;
    showDetailed = false;

    _shortTimer = Timer(const Duration(seconds: 2), () {
      showGeneric = true;
      notifyListeners();
    });

    _longTimer = Timer(const Duration(seconds: 5), () {
      showDetailed = true;
      notifyListeners();
    });
  }

  void stop() {
    _shortTimer?.cancel();
    _longTimer?.cancel();
    stageLabel = null;
    showGeneric = false;
    showDetailed = false;
    notifyListeners();
  }

  void addLog(String entry) {
    log.add('${DateTime.now().toIso8601String()}  $entry');
  }

  void setStage(String label) {
    addLog(label);
    stageLabel = label;
    notifyListeners();
  }

  void showDetailsDialog(BuildContext context, {required String title}) {
    showDialog<void>(
      context: context,
      builder: (context) {
        return AlertDialog(
          title: Text(title),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView.separated(
              shrinkWrap: true,
              itemCount: log.length,
              separatorBuilder: (context, index) => const Divider(height: 12),
              itemBuilder: (context, index) => Text(log[index]),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(context).pop(),
              child: const Text('Close'),
            ),
          ],
        );
      },
    );
  }

  @override
  void dispose() {
    _shortTimer?.cancel();
    _longTimer?.cancel();
    super.dispose();
  }
}

class StageLoadingScaffold extends StatelessWidget {
  final StageProgressController controller;
  final String detailsTitle;

  const StageLoadingScaffold({
    super.key,
    required this.controller,
    required this.detailsTitle,
  });

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: controller,
      builder: (context, _) {
        final stageText = controller.showDetailed
            ? controller.stageLabel
            : (controller.showGeneric ? 'Loading...' : null);
        return Scaffold(
          body: GestureDetector(
            onTap: () =>
                controller.showDetailsDialog(context, title: detailsTitle),
            child: Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const CircularProgressIndicator(),
                  if (stageText != null) ...[
                    const SizedBox(height: 12),
                    Text(stageText),
                  ],
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
