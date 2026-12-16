import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';
import 'package:uuid/uuid.dart';

import '../../../../../cubits/task_cubit.dart';
import '../../../../../models/task.dart';

class BulkImportConfirmationPage extends StatefulWidget {
  final List<Task> tasks;
  final List<Map<String, dynamic>> rawEntries;
  final TaskCubit taskCubit;
  final String? householdId;
  final fb.User? currentUser;
  final Widget Function(BuildContext context, Task task) buildPreviewCard;

  const BulkImportConfirmationPage({
    super.key,
    required this.tasks,
    required this.rawEntries,
    required this.taskCubit,
    required this.householdId,
    required this.currentUser,
    required this.buildPreviewCard,
  });

  @override
  State<BulkImportConfirmationPage> createState() =>
      _BulkImportConfirmationPageState();
}

class _BulkImportConfirmationPageState
    extends State<BulkImportConfirmationPage> {
  bool _isFinalizing = false;

  Future<void> _finalizeImport() async {
    setState(() => _isFinalizing = true);
    try {
      const uuid = Uuid();
      final prepared = <Task>[];

      for (int i = 0; i < widget.tasks.length; i++) {
        var task = widget.tasks[i];
        final raw = widget.rawEntries[i];

        if (task.id.trim().isEmpty) {
          task = task.copyWith(id: uuid.v4());
        }

        final currentHouseholdId = task.householdId;
        if ((currentHouseholdId == null || currentHouseholdId.trim().isEmpty) &&
            widget.householdId != null) {
          task = task.copyWith(householdId: widget.householdId);
        }

        final rawCreatedBy =
            raw['createdBy']?.toString() ?? raw['created_by']?.toString();
        final fallbackCreator =
            (rawCreatedBy == null || rawCreatedBy.trim().isEmpty)
            ? widget.currentUser?.uid
            : rawCreatedBy;

        final currentAssignedToId = task.assignedToId;
        if (!task.isHouseholdTask &&
            (currentAssignedToId == null ||
                currentAssignedToId.trim().isEmpty) &&
            fallbackCreator != null &&
            fallbackCreator.isNotEmpty) {
          task = task.copyWith(
            assignedToId: fallbackCreator,
            assignedToName:
                task.assignedToName ??
                widget.currentUser?.displayName ??
                widget.currentUser?.email,
          );
        }

        prepared.add(task);
      }

      await widget.taskCubit.addTasksBatch(prepared);

      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Imported ${widget.tasks.length} tasks.')),
      );
      Navigator.of(context).pop();
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('Import failed: $e')));
    } finally {
      if (mounted) {
        setState(() => _isFinalizing = false);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: Text('Preview Import (${widget.tasks.length})')),
      body: ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
        itemCount: widget.tasks.length,
        itemBuilder: (context, index) {
          return widget.buildPreviewCard(context, widget.tasks[index]);
        },
      ),
      bottomNavigationBar: SafeArea(
        minimum: const EdgeInsets.fromLTRB(16, 8, 16, 16),
        child: SizedBox(
          width: double.infinity,
          child: ElevatedButton(
            onPressed: _isFinalizing ? null : _finalizeImport,
            child: _isFinalizing
                ? const SizedBox(
                    width: 20,
                    height: 20,
                    child: CircularProgressIndicator(strokeWidth: 2),
                  )
                : const Text('FINALIZE IMPORT'),
          ),
        ),
      ),
    );
  }
}
