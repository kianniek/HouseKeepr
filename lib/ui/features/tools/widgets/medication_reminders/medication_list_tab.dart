import 'package:flutter/material.dart';
import 'package:housekeepr/models/medication.dart';
import 'package:housekeepr/ui/common/design_tokens.dart';
import 'package:housekeepr/ui/common/widgets/empty_state.dart';

class MedicationListTab extends StatelessWidget {
  final List<Medication> medications;
  final void Function(Medication med) onTapMedication;
  final void Function(Medication med, bool isActive) onToggleActive;
  final void Function(Medication med) onDeleteMedication;

  const MedicationListTab({
    super.key,
    required this.medications,
    required this.onTapMedication,
    required this.onToggleActive,
    required this.onDeleteMedication,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    if (medications.isEmpty) {
      return Center(
        child: EmptyStateWidget(
          icon: Icons.medication_outlined,
          message: 'No medications added yet',
          subMessage: 'Tap the button below to add your first medication.',
        ),
      );
    }

    final activeMeds = medications.where((m) => m.isActive).toList();
    final inactiveMeds = medications.where((m) => !m.isActive).toList();

    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        88 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        if (activeMeds.isNotEmpty) ...[
          Text(
            'ACTIVE MEDICATIONS (${activeMeds.length})',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: colorScheme.primary,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 8),
          ...activeMeds.map(
            (m) => MedicationCard(
              medication: m,
              colorScheme: colorScheme,
              onTap: () => onTapMedication(m),
              onToggleActive: (val) => onToggleActive(m, val),
              onDelete: () => onDeleteMedication(m),
            ),
          ),
          const SizedBox(height: 24),
        ],
        if (inactiveMeds.isNotEmpty) ...[
          Text(
            'INACTIVE / PAUSED (${inactiveMeds.length})',
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.bold,
              color: colorScheme.outline,
              letterSpacing: 1.1,
            ),
          ),
          const SizedBox(height: 8),
          ...inactiveMeds.map(
            (m) => MedicationCard(
              medication: m,
              colorScheme: colorScheme,
              onTap: () => onTapMedication(m),
              onToggleActive: (val) => onToggleActive(m, val),
              onDelete: () => onDeleteMedication(m),
            ),
          ),
        ],
      ],
    );
  }
}

class MedicationCard extends StatelessWidget {
  final Medication medication;
  final ColorScheme colorScheme;
  final VoidCallback onTap;
  final ValueChanged<bool> onToggleActive;
  final VoidCallback onDelete;

  const MedicationCard({
    super.key,
    required this.medication,
    required this.colorScheme,
    required this.onTap,
    required this.onToggleActive,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final timesStr = medication.notificationTimes
        .map((t) => t.format24h())
        .join(', ');
    final String recurrenceStr;
    switch (medication.recurrenceType) {
      case MedicationRecurrenceType.daily:
        recurrenceStr = 'Daily';
        break;
      case MedicationRecurrenceType.specificDaysOfWeek:
        const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
        recurrenceStr = medication.daysOfWeek
            .map((d) => days[d - 1])
            .join(', ');
        break;
      case MedicationRecurrenceType.intervalDays:
        recurrenceStr = 'Every ${medication.intervalDays} days';
        break;
    }

    return Card(
      elevation: AppElevation.flat,
      margin: const EdgeInsets.symmetric(vertical: AppSpacing.micro),
      color: medication.isActive
          ? colorScheme.surfaceContainerLow
          : colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
      shape: const RoundedRectangleBorder(
        borderRadius: AppRadii.cardBorderRadius,
      ),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: medication.isActive
              ? colorScheme.primaryContainer
              : colorScheme.surfaceContainerHighest,
          child: Icon(
            Icons.medication,
            color: medication.isActive
                ? colorScheme.onPrimaryContainer
                : colorScheme.outline,
          ),
        ),
        title: Text(
          medication.name,
          style: TextStyle(
            fontWeight: FontWeight.bold,
            color: medication.isActive ? null : colorScheme.outline,
          ),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (medication.dosage.isNotEmpty)
              Text(
                medication.dosage,
                style: TextStyle(
                  color: medication.isActive
                      ? colorScheme.onSurfaceVariant
                      : colorScheme.outline,
                ),
              ),
            Text(
              '$recurrenceStr • $timesStr',
              style: TextStyle(
                fontSize: 12,
                color: medication.isActive
                    ? colorScheme.primary
                    : colorScheme.outline,
              ),
            ),
          ],
        ),
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Switch(value: medication.isActive, onChanged: onToggleActive),
            IconButton(
              icon: const Icon(Icons.delete_outline),
              color: colorScheme.error,
              onPressed: onDelete,
            ),
          ],
        ),
      ),
    );
  }
}
