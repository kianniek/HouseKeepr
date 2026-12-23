import 'package:flutter/material.dart';
import 'package:housekeepr/ui/common/design_tokens.dart';

class TaskRoomFilters extends StatelessWidget {
  final List<String> rooms;
  final String selectedRoom;
  final bool myTasksOnly;
  final VoidCallback onToggleMyTasks;
  final ValueChanged<String> onSelectRoom;

  const TaskRoomFilters({
    super.key,
    required this.rooms,
    required this.selectedRoom,
    required this.myTasksOnly,
    required this.onToggleMyTasks,
    required this.onSelectRoom,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;

    return SizedBox(
      height: AppSizing.minTapTarget,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: AppSpacing.card),
        children: [
          Padding(
            padding: const EdgeInsetsDirectional.only(end: AppSpacing.inline),
            child: FilterChip(
              avatar: Icon(
                Icons.person_outline,
                size: AppSizing.iconXs,
                color: myTasksOnly
                    ? scheme.onSecondaryContainer
                    : scheme.onSurfaceVariant,
              ),
              label: const Text('My Tasks'),
              selected: myTasksOnly,
              onSelected: (_) => onToggleMyTasks(),
              selectedColor: scheme.secondaryContainer,
              backgroundColor: scheme.surfaceContainerHighest,
              checkmarkColor: scheme.onSecondaryContainer,
              labelStyle: theme.textTheme.bodySmall?.copyWith(
                color: myTasksOnly
                    ? scheme.onSecondaryContainer
                    : scheme.onSurfaceVariant,
                fontWeight: myTasksOnly ? FontWeight.w600 : FontWeight.normal,
              ),
              side: BorderSide.none,
              shape: const RoundedRectangleBorder(
                borderRadius: AppRadii.pillBorderRadius,
              ),
            ),
          ),
          ...rooms.map((room) {
            final isSelected = room == selectedRoom;
            return Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.inline),
              child: FilterChip(
                label: Text(room),
                selected: isSelected,
                onSelected: (_) => onSelectRoom(room),
                selectedColor: scheme.primaryContainer,
                backgroundColor: scheme.surfaceContainerHighest,
                checkmarkColor: scheme.onPrimaryContainer,
                labelStyle: theme.textTheme.bodySmall?.copyWith(
                  color: isSelected
                      ? scheme.onPrimaryContainer
                      : scheme.onSurfaceVariant,
                  fontWeight: isSelected ? FontWeight.w600 : FontWeight.normal,
                ),
                side: BorderSide.none,
                shape: const RoundedRectangleBorder(
                  borderRadius: AppRadii.pillBorderRadius,
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
