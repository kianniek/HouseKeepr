import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../cubits/task_cubit.dart';
import '../../../../../generated/app_localizations.dart';
import '../../../../../models/task.dart';
import '../../../../common/widgets/keyboard_inset_padding.dart';
import 'bulk_import_confirmation_page.dart';
import 'tasks_page_card.dart';

String _bulkTemplateJson() {
  final template = [
    {
      'title': "String (e.g., 'Dweil de vloer')",
      'description': 'String (Optional - extra details about the task)',
      'priority': 'Integer (0=low, 1=medium, 2=high, 3=urgent)',
      'deadline': "String (ISO 8601 format: '2026-04-20T12:00:00Z')",
      'room':
          "String (Options: 'Bathroom', 'Kitchen', 'Bedroom', 'Living Room')",
      'isRepeating': 'Boolean (true or false)',
      'repeatRule':
          "String (Format: 'every:1:day', 'every:2:week', or 'monthly')",
      'repeatDays':
          'Array of Integers (1=Mon through 7=Sun; e.g., [1, 3] for Mon/Wed)',
    },
  ];

  return const JsonEncoder.withIndent('  ').convert(template);
}

Future<void> showTaskBulkImportSheet(
  BuildContext context, {
  required TextEditingController controller,
  required String? householdId,
  required fb.User? currentUser,
}) async {
  Future<void> copyTemplate() async {
    try {
      final jsonStr = _bulkTemplateJson();
      await Clipboard.setData(ClipboardData(text: jsonStr));
      if (!context.mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(AppLocalizations.of(context).templateCopied)),
      );
    } catch (e) {
      if (!context.mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Failed to copy template: $e')));
    }
  }

  Future<void> confirmBulkImport(BuildContext sheetContext) async {
    final raw = controller.text.trim();
    if (raw.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please paste a JSON array of tasks')),
      );
      return;
    }

    try {
      final decoded = json.decode(raw);
      if (decoded is! List) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('Expected a JSON array of task objects'),
          ),
        );
        return;
      }

      final rawEntries = <Map<String, dynamic>>[];
      final tasks = <Task>[];

      for (final e in decoded) {
        try {
          if (e is Map) {
            final map = Map<String, dynamic>.from(e);
            rawEntries.add(map);
            tasks.add(Task.fromMap(map));
          } else if (e is String) {
            final m = Map<String, dynamic>.from(json.decode(e) as Map);
            rawEntries.add(m);
            tasks.add(Task.fromMap(m));
          }
        } catch (_) {}
      }

      if (tasks.isEmpty) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('No valid task objects found')),
        );
        return;
      }

      Navigator.of(sheetContext).pop();
      Navigator.of(context).push(
        MaterialPageRoute(
          builder: (ctx) => BulkImportConfirmationPage(
            tasks: tasks,
            rawEntries: rawEntries,
            taskCubit: context.read<TaskCubit>(),
            householdId: householdId,
            currentUser: currentUser,
            buildPreviewCard: (c, task) => TasksPageCard(
              task: task,
              householdId: householdId,
              currentUser: currentUser,
            ),
          ),
        ),
      );
    } catch (e) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Invalid JSON: $e')));
    }
  }

  controller.clear();
  await showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    showDragHandle: true,
    builder: (sheetContext) {
      final l10n = AppLocalizations.of(sheetContext);
      return KeyboardInsetPadding(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                l10n.bulkImportMode,
                style: Theme.of(sheetContext).textTheme.titleLarge,
              ),
              const SizedBox(height: 8),
              Text(l10n.bulkImportTasksHint),
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: copyTemplate,
                icon: const Icon(Icons.copy),
                label: Text(l10n.copyTemplate),
              ),
              const SizedBox(height: 12),
              TextField(
                controller: controller,
                maxLines: 8,
                decoration: InputDecoration(
                  labelText: l10n.taskJsonArrayLabel,
                  hintText: '[{"title":"Vacuum living room"}]',
                  border: const OutlineInputBorder(),
                ),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: ElevatedButton(
                  onPressed: () => confirmBulkImport(sheetContext),
                  child: Text(l10n.confirmAndPreview),
                ),
              ),
            ],
          ),
        ),
      );
    },
  );
}
