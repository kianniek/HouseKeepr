import 'package:flutter/material.dart';
import 'package:googleapis/calendar/v3.dart' as calendar;

import '../../../../../services/calendar_service.dart';

class CalendarPickerSheet extends StatefulWidget {
  final CalendarService calendarService;
  final List<calendar.CalendarListEntry> calendars;
  final String? selectedId;
  final Future<void> Function() onRefresh;

  const CalendarPickerSheet({
    super.key,
    required this.calendarService,
    required this.calendars,
    required this.selectedId,
    required this.onRefresh,
  });

  @override
  State<CalendarPickerSheet> createState() => _CalendarPickerSheetState();
}

class _CalendarPickerSheetState extends State<CalendarPickerSheet> {
  late List<calendar.CalendarListEntry> _calendars = widget.calendars;
  bool _refreshing = false;

  Future<void> _refresh() async {
    setState(() => _refreshing = true);
    try {
      final calendars = await widget.calendarService.listCalendars();
      if (mounted) setState(() => _calendars = calendars);
      await widget.onRefresh();
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to refresh calendars: $error')),
        );
      }
    } finally {
      if (mounted) setState(() => _refreshing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListTile(
            title: const Text('Choose calendar'),
            trailing: IconButton(
              tooltip: 'Refresh calendars',
              onPressed: _refreshing ? null : _refresh,
              icon: _refreshing
                  ? const SizedBox(
                      width: 20,
                      height: 20,
                      child: CircularProgressIndicator(strokeWidth: 2),
                    )
                  : const Icon(Icons.refresh),
            ),
          ),
          Flexible(
            child: ListView.builder(
              shrinkWrap: true,
              itemCount: _calendars.length,
              itemBuilder: (context, index) {
                final entry = _calendars[index];
                return ListTile(
                  leading: CircleAvatar(
                    radius: 8,
                    backgroundColor: _parseColor(entry.backgroundColor),
                  ),
                  title: Text(entry.summary ?? entry.id ?? 'Calendar'),
                  trailing: entry.id == widget.selectedId
                      ? const Icon(Icons.check)
                      : null,
                  onTap: entry.id == null
                      ? null
                      : () => Navigator.of(context).pop(entry),
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Color _parseColor(String? value) {
    if (value == null) return Theme.of(context).colorScheme.primary;
    final hex = value.replaceFirst('#', '');
    final sixDigit = hex.length == 6 ? 'FF$hex' : hex;
    final color = int.tryParse(sixDigit, radix: 16);
    return color == null ? Theme.of(context).colorScheme.primary : Color(color);
  }
}
