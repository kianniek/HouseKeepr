import 'package:flutter/material.dart';
import 'package:housekeepr/models/medication.dart';
import 'package:housekeepr/repositories/local_medication_repository.dart';
import 'package:housekeepr/ui/common/app_theme.dart';
import 'package:housekeepr/ui/common/design_tokens.dart';
import 'package:housekeepr/ui/common/widgets/empty_state.dart';

class MedicationScheduleTab extends StatelessWidget {
  final WidgetDoseSummary? todaySummary;
  final bool hasMedications;
  final void Function(TimeOfDaySlot slot, bool currentValue) onToggleSlot;
  final void Function(DoseInstance dose) onToggleDose;
  final void Function(DoseInstance dose, DoseStatus status) onSetDoseStatus;

  const MedicationScheduleTab({
    super.key,
    required this.todaySummary,
    required this.hasMedications,
    required this.onToggleSlot,
    required this.onToggleDose,
    required this.onSetDoseStatus,
  });

  @override
  Widget build(BuildContext context) {
    final colorScheme = Theme.of(context).colorScheme;
    final summary = todaySummary;
    if (summary == null || summary.allDoses.isEmpty) {
      return Center(
        child: EmptyStateWidget(
          icon: Icons.check_circle_outline,
          message: 'No doses scheduled for today',
          subMessage: hasMedications
              ? 'All your medications are scheduled on other days.'
              : 'Add your medications to start tracking reminders.',
        ),
      );
    }

    final semantic = AppSemanticColors.of(context);
    return ListView(
      padding: EdgeInsets.fromLTRB(
        16,
        16,
        16,
        88 + MediaQuery.paddingOf(context).bottom,
      ),
      children: [
        MedicationSlotCard(
          title: 'Daytime',
          icon: Icons.wb_sunny_rounded,
          iconColor: semantic.daytimeAccent,
          doses: summary.morningDoses,
          isTaken: summary.isMorningTaken,
          onToggleSlot: () =>
              onToggleSlot(TimeOfDaySlot.morning, summary.isMorningTaken),
          onToggleDose: onToggleDose,
          onSkipDose: (dose) => onSetDoseStatus(dose, DoseStatus.skipped),
          colorScheme: colorScheme,
        ),
        const SizedBox(height: 16),
        MedicationSlotCard(
          title: 'Evening',
          icon: Icons.nightlight_round,
          iconColor: semantic.eveningAccent,
          doses: summary.eveningDoses,
          isTaken: summary.isEveningTaken,
          onToggleSlot: () =>
              onToggleSlot(TimeOfDaySlot.evening, summary.isEveningTaken),
          onToggleDose: onToggleDose,
          onSkipDose: (dose) => onSetDoseStatus(dose, DoseStatus.skipped),
          colorScheme: colorScheme,
        ),
      ],
    );
  }
}

class MedicationSlotCard extends StatelessWidget {
  final String title;
  final IconData icon;
  final Color iconColor;
  final List<DoseInstance> doses;
  final bool isTaken;
  final VoidCallback onToggleSlot;
  final void Function(DoseInstance dose) onToggleDose;
  final void Function(DoseInstance dose) onSkipDose;
  final ColorScheme colorScheme;

  const MedicationSlotCard({
    super.key,
    required this.title,
    required this.icon,
    required this.iconColor,
    required this.doses,
    required this.isTaken,
    required this.onToggleSlot,
    required this.onToggleDose,
    required this.onSkipDose,
    required this.colorScheme,
  });

  @override
  Widget build(BuildContext context) {
    if (doses.isEmpty) {
      return Card(
        elevation: AppElevation.flat,
        color: colorScheme.surfaceContainerHighest.withValues(alpha: 0.3),
        shape: const RoundedRectangleBorder(
          borderRadius: AppRadii.cardBorderRadius,
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.card),
          child: Row(
            children: [
              Icon(icon, color: iconColor.withValues(alpha: 0.4), size: 28),
              const SizedBox(width: 12),
              Text(
                '$title — No doses scheduled',
                style: TextStyle(
                  color: colorScheme.onSurfaceVariant.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return Card(
      elevation: AppElevation.flat,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadii.cardBorderRadius,
        side: BorderSide(
          color: isTaken
              ? colorScheme.primary.withValues(alpha: 0.4)
              : colorScheme.outlineVariant.withValues(alpha: 0.5),
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(AppSpacing.card),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Icon(icon, color: iconColor, size: 28),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      Text(
                        isTaken
                            ? 'All doses marked as taken'
                            : '${doses.where((d) => d.isTaken).length}/${doses.length} taken',
                        style: TextStyle(
                          fontSize: 12,
                          color: isTaken
                              ? colorScheme.primary
                              : colorScheme.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
                Switch(value: isTaken, onChanged: (_) => onToggleSlot()),
              ],
            ),
            const Divider(height: 24),
            ...doses.map(
              (dose) => MedicationDoseRow(
                dose: dose,
                colorScheme: colorScheme,
                onToggle: () => onToggleDose(dose),
                onSkip: () => onSkipDose(dose),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class MedicationDoseRow extends StatelessWidget {
  final DoseInstance dose;
  final ColorScheme colorScheme;
  final VoidCallback onToggle;
  final VoidCallback onSkip;

  const MedicationDoseRow({
    super.key,
    required this.dose,
    required this.colorScheme,
    required this.onToggle,
    required this.onSkip,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6.0),
      child: Row(
        children: [
          Checkbox(value: dose.isTaken, onChanged: (_) => onToggle()),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  dose.medicationName,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    decoration: dose.isTaken
                        ? TextDecoration.lineThrough
                        : null,
                  ),
                ),
                Text(
                  '${dose.time.format24h()}${dose.dosage.isNotEmpty ? ' • ${dose.dosage}' : ''}',
                  style: TextStyle(
                    fontSize: 12,
                    color: colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
          if (dose.isSkipped)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
              decoration: BoxDecoration(
                color: colorScheme.errorContainer,
                borderRadius: BorderRadius.circular(12),
              ),
              child: Text(
                'Skipped',
                style: TextStyle(
                  fontSize: 11,
                  color: colorScheme.onErrorContainer,
                ),
              ),
            )
          else
            IconButton(
              icon: Icon(Icons.block, size: 20, color: colorScheme.outline),
              tooltip: 'Skip dose',
              onPressed: onSkip,
            ),
        ],
      ),
    );
  }
}
