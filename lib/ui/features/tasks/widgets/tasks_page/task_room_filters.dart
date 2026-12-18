import 'package:flutter/material.dart';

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
      height: 48,
      child: ListView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        children: [
          Padding(
            padding: const EdgeInsets.only(right: 8),
            child: FilterChip(
              avatar: Icon(
                Icons.person_outline,
                size: 16,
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
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
          ...rooms.map((room) {
            final isSelected = room == selectedRoom;
            return Padding(
              padding: const EdgeInsets.only(right: 8),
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
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            );
          }),
        ],
      ),
    );
  }
}
