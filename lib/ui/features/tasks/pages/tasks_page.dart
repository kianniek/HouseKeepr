import 'package:firebase_auth/firebase_auth.dart' as fb;
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../../../cubits/task_cubit.dart';
import '../../../../home_screen.dart';
import '../../../../models/task.dart';
import '../../../../services/app_haptics.dart';
import '../../../../services/task_rescheduler.dart';
import '../../../common/widgets/undo_toast.dart';
import '../widgets/rebalance_tasks_sheet.dart';
import '../widgets/task_add_dialog.dart';
import '../widgets/tasks_page/task_bulk_import_sheet.dart';
import '../widgets/tasks_page/task_list_view.dart';
import '../widgets/tasks_page/task_room_filters.dart';
import '../widgets/workload_calendar_card.dart';

class TasksPage extends StatefulWidget {
  final String? householdId;
  final fb.User? currentUser;
  final DateTime? initialSelectedDate;
  const TasksPage({
    super.key,
    this.householdId,
    this.currentUser,
    this.initialSelectedDate,
  });

  @override
  State<TasksPage> createState() => _TasksPageState();
}

class _TasksPageState extends State<TasksPage> {
  static const String _selectedRoomKey = 'tasks_selected_room_v1';
  static const String _myTasksOnlyKey = 'tasks_my_tasks_only_v1';

  String _selectedRoom = 'Everything';
  bool _hasUserSelectedRoom = false;
  bool _myTasksOnly = false;
  bool _dueSoonExpanded = true;
  bool _upcomingExpanded = true;
  bool _wheneverExpanded = true;
  bool _doneExpanded = false;
  bool _overdueExpanded = true;
  bool _dayScheduledExpanded = true;
  bool _highlightAutoBalance = false;
  DateTime? _selectedCalendarDate;
  DateTime _focusedCalendarDate = DateTime.now();
  bool _isCalendarMonthView = false;
  final List<String> _rooms = [
    'Everything',
    'Bathroom',
    'Kitchen',
    'Bedroom',
    'Living Room',
  ];
  final TextEditingController _bulkImportController = TextEditingController();

  @override
  void initState() {
    super.initState();
    _selectedCalendarDate = widget.initialSelectedDate;
    if (widget.initialSelectedDate != null) {
      _focusedCalendarDate = widget.initialSelectedDate!;
    }
    _loadFilters();
    HomeScreen.highlightAutoBalanceNotifier.addListener(
      _onHighlightAutoBalance,
    );
    HomeScreen.openRebalanceSheetNotifier.addListener(
      _onOpenRebalanceSheetSignal,
    );
    HomeScreen.openNewTaskSheetNotifier.addListener(_onOpenNewTaskSheet);
    HomeScreen.selectTasksDateNotifier.addListener(_onSelectTasksDate);
    if (HomeScreen.openRebalanceSheetNotifier.value) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _consumePendingRebalanceSheet();
      });
    }
  }

  @override
  void dispose() {
    HomeScreen.highlightAutoBalanceNotifier.removeListener(
      _onHighlightAutoBalance,
    );
    HomeScreen.openRebalanceSheetNotifier.removeListener(
      _onOpenRebalanceSheetSignal,
    );
    HomeScreen.openNewTaskSheetNotifier.removeListener(_onOpenNewTaskSheet);
    HomeScreen.selectTasksDateNotifier.removeListener(_onSelectTasksDate);
    _bulkImportController.dispose();
    super.dispose();
  }

  void _onSelectTasksDate() {
    final target = HomeScreen.selectTasksDateNotifier.value;
    if (!mounted || target == null) return;
    HomeScreen.selectTasksDateNotifier.value = null;
    setState(() {
      _selectedCalendarDate = target;
      _focusedCalendarDate = target;
    });
  }

  void _onOpenNewTaskSheet() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      showTaskAddEditDialog(
        context,
        householdId: widget.householdId,
        currentUser: widget.currentUser,
        onBulkImportTap: _showBulkImportSheet,
        initialDeadline: _selectedCalendarDate,
      );
    });
  }

  void _onHighlightAutoBalance() {
    if (!mounted) return;
    setState(() => _highlightAutoBalance = true);
    Future.delayed(const Duration(seconds: 3), () {
      if (mounted) {
        setState(() => _highlightAutoBalance = false);
      }
    });
  }

  void _onOpenRebalanceSheetSignal() {
    if (!HomeScreen.openRebalanceSheetNotifier.value) return;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _consumePendingRebalanceSheet();
    });
  }

  Future<void> _consumePendingRebalanceSheet() async {
    if (!mounted || !HomeScreen.openRebalanceSheetNotifier.value) return;
    HomeScreen.openRebalanceSheetNotifier.value = false;
    final cubit = context.read<TaskCubit>();
    await cubit.initializationFuture;
    if (!mounted) return;
    await _openRebalanceSheet(fromNotification: true);
  }

  Future<void> _openRebalanceSheet({
    Set<String>? targetTaskIds,
    bool fromNotification = false,
  }) async {
    final cubit = context.read<TaskCubit>();
    final allTasks = cubit.state.tasks;
    final eligible = TaskRescheduler.getEligibleRebalanceTasks(
      targetTaskIds == null
          ? allTasks
          : allTasks.where((t) => targetTaskIds.contains(t.id)).toList(),
    );
    if (eligible.isEmpty) {
      if (fromNotification && mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(
            content: Text('No overdue or due-today tasks to auto-balance.'),
          ),
        );
      }
      return;
    }

    final updates = await showRebalanceTasksSheet(
      context,
      allTasks: allTasks,
      targetTaskIds: targetTaskIds,
    );
    if (!mounted || updates == null || updates.isEmpty) return;

    final previous = await cubit.batchRescheduleTasks(updates);
    AppHaptics.instance.confirm();
    if (!mounted || previous.isEmpty) return;
    showUndoToast(
      context,
      message:
          'Balanced ${previous.length} ${previous.length == 1 ? 'task' : 'tasks'}',
      icon: Icons.auto_awesome,
      onUndo: () => cubit.restoreTasks(previous),
    );
  }

  Future<void> _loadFilters() async {
    final prefs = await SharedPreferences.getInstance();
    final savedRoom = prefs.getString(_selectedRoomKey);
    final savedMyTasks = prefs.getBool(_myTasksOnlyKey) ?? false;
    if (!mounted) return;
    setState(() {
      if (!_hasUserSelectedRoom &&
          savedRoom != null &&
          _rooms.contains(savedRoom)) {
        _selectedRoom = savedRoom;
      }
      _myTasksOnly = savedMyTasks;
    });
  }

  Future<void> _toggleMyTasks() async {
    final next = !_myTasksOnly;
    setState(() => _myTasksOnly = next);
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_myTasksOnlyKey, next);
  }

  Future<void> _selectRoom(String room) async {
    setState(() {
      _hasUserSelectedRoom = true;
      _selectedRoom = room;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_selectedRoomKey, room);
  }

  Future<void> _showBulkImportSheet() => showTaskBulkImportSheet(
    context,
    controller: _bulkImportController,
    householdId: widget.householdId,
    currentUser: widget.currentUser,
  );

  List<Task> _filterTasks(List<Task> tasks) {
    var filtered = tasks.where((t) => !t.archived).toList();
    if (_selectedRoom != 'Everything') {
      filtered = filtered.where((t) => t.room == _selectedRoom).toList();
    }
    if (_myTasksOnly) {
      final uid = widget.currentUser?.uid;
      if (uid != null) {
        filtered = filtered.where((t) => t.assignedToId == uid).toList();
      } else {
        filtered = [];
      }
    }
    return filtered;
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<TaskCubit, TaskState>(
      builder: (context, state) {
        final filtered = _filterTasks(state.tasks);
        final eligibleForRebalance = TaskRescheduler.getEligibleRebalanceTasks(
          filtered,
        );
        return Scaffold(
          appBar: AppBar(
            title: const Text('Tasks'),
            actions: [
              if (eligibleForRebalance.isNotEmpty)
                IconButton(
                  icon: const Icon(Icons.auto_awesome),
                  tooltip: 'Auto-balance tasks',
                  onPressed: () => _openRebalanceSheet(
                    targetTaskIds: eligibleForRebalance
                        .map((t) => t.id)
                        .toSet(),
                  ),
                ),
            ],
          ),
          body: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const SizedBox(height: 12),
              TaskRoomFilters(
                rooms: _rooms,
                selectedRoom: _selectedRoom,
                myTasksOnly: _myTasksOnly,
                onToggleMyTasks: _toggleMyTasks,
                onSelectRoom: _selectRoom,
              ),
              WorkloadCalendarCard(
                tasks: filtered,
                focusedDate: _focusedCalendarDate,
                selectedDate: _selectedCalendarDate,
                isMonthView: _isCalendarMonthView,
                onDateSelected: (date) {
                  setState(() {
                    _selectedCalendarDate = date;
                    if (date != null && _isCalendarMonthView) {
                      _focusedCalendarDate = date;
                    }
                  });
                },
                onFocusedDateChanged: (date) {
                  setState(() => _focusedCalendarDate = date);
                },
                onViewModeChanged: (isMonth) {
                  setState(() {
                    _isCalendarMonthView = isMonth;
                    if (!isMonth) {
                      _focusedCalendarDate = DateTime.now();
                    }
                  });
                },
              ),
              Expanded(
                child: _selectedCalendarDate != null
                    ? DayFilteredTaskListView(
                        filtered: filtered,
                        selectedDay: _selectedCalendarDate!,
                        householdId: widget.householdId,
                        currentUser: widget.currentUser,
                        overdueExpanded: _overdueExpanded,
                        dayScheduledExpanded: _dayScheduledExpanded,
                        doneExpanded: _doneExpanded,
                        onToggleOverdue: () => setState(
                          () => _overdueExpanded = !_overdueExpanded,
                        ),
                        onToggleDayScheduled: () => setState(
                          () => _dayScheduledExpanded = !_dayScheduledExpanded,
                        ),
                        onToggleDone: () =>
                            setState(() => _doneExpanded = !_doneExpanded),
                        onShowAllTasks: () =>
                            setState(() => _selectedCalendarDate = null),
                      )
                    : TaskListView(
                        filtered: filtered,
                        householdId: widget.householdId,
                        currentUser: widget.currentUser,
                        dueSoonExpanded: _dueSoonExpanded,
                        upcomingExpanded: _upcomingExpanded,
                        wheneverExpanded: _wheneverExpanded,
                        doneExpanded: _doneExpanded,
                        highlightAutoBalance: _highlightAutoBalance,
                        onToggleDueSoon: () => setState(
                          () => _dueSoonExpanded = !_dueSoonExpanded,
                        ),
                        onToggleUpcoming: () => setState(
                          () => _upcomingExpanded = !_upcomingExpanded,
                        ),
                        onToggleWhenever: () => setState(
                          () => _wheneverExpanded = !_wheneverExpanded,
                        ),
                        onToggleDone: () =>
                            setState(() => _doneExpanded = !_doneExpanded),
                        onOpenRebalance: (ids) =>
                            _openRebalanceSheet(targetTaskIds: ids),
                      ),
              ),
            ],
          ),
          floatingActionButton: FloatingActionButton(
            onPressed: () {
              showTaskAddEditDialog(
                context,
                householdId: widget.householdId,
                currentUser: widget.currentUser,
                onBulkImportTap: _showBulkImportSheet,
                initialDeadline: _selectedCalendarDate,
              );
            },
            tooltip: 'Add Task',
            child: const Icon(Icons.add),
          ),
        );
      },
    );
  }
}
