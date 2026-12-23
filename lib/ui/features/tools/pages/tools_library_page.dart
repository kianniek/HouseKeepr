import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:health_keepr/health_keepr.dart';
import 'package:housekeepr/ui/common/design_tokens.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../widgets/coffee_picker_page.dart';
import '../widgets/tool_library_card.dart';
import '../widgets/tool_personal_budget_page.dart';
import 'medication_reminders_page.dart';

class ToolItem {
  final String title;
  final String subtitle;
  final ToolCategory category;
  final IconData icon;
  final Widget destination;
  final String? shortcutId;
  final String? shortcutUri;
  final String? shortcutIconKey;

  const ToolItem({
    required this.title,
    required this.subtitle,
    required this.category,
    required this.icon,
    required this.destination,
    this.shortcutId,
    this.shortcutUri,
    this.shortcutIconKey,
  });
}

class ToolsLibraryPage extends StatefulWidget {
  final String? householdId;

  const ToolsLibraryPage({super.key, this.householdId});

  @override
  State<ToolsLibraryPage> createState() => _ToolsLibraryPageState();
}

//enum for the categories of tools, this is used for filtering the tools in the library
enum ToolCategory {
  financeUtilities('Finance'),
  healthUtilities('Health'),
  statusUtilities('Status'),
  kitchenUtilities('Kitchen');

  final String displayName;

  const ToolCategory(this.displayName);
}

enum ToolSortOption {
  name('Name'),
  lastUsed('Last used');

  final String displayName;

  const ToolSortOption(this.displayName);
}

class _ToolsLibraryPageState extends State<ToolsLibraryPage> {
  static const String _isGridViewKey = 'tools_library_is_grid_view';
  static const String _selectedCategoryKey =
      'tools_library_selected_category_v1';
  static const String _sortOptionKey = 'tools_library_sort_option_v1';
  static const String _sortReversedKey = 'tools_library_sort_reversed_v1';
  static const String _lastUsedKey = 'tools_library_last_used_v1';
  static const MethodChannel _shortcutsChannel = MethodChannel(
    'housekeepr/shortcuts',
  );

  ToolCategory? _selectedCategory;
  ToolSortOption _sortOption = ToolSortOption.name;
  bool _isSortReversed = false;
  Map<String, int> _lastUsedTimestamps = {};
  bool _isGridView = false;
  bool _hasUserToggledView = false;
  bool _hasUserSelectedCategory = false;
  bool _hasUserSelectedSort = false;
  bool _hasUserToggledSortDirection = false;
  bool _canPinShortcuts = false;

  @override
  void initState() {
    super.initState();
    _loadPreferences();
    _checkPinShortcutSupport();
  }

  Future<void> _checkPinShortcutSupport() async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      final supported =
          await _shortcutsChannel.invokeMethod<bool>('canPinShortcuts') ??
          false;
      if (mounted && supported) {
        setState(() => _canPinShortcuts = true);
      }
    } catch (_) {}
  }

  Future<void> _pinToolShortcut(ToolItem tool) async {
    final id = tool.shortcutId;
    final uri = tool.shortcutUri;
    final iconKey = tool.shortcutIconKey;
    if (id == null || uri == null || iconKey == null) return;
    try {
      await _shortcutsChannel.invokeMethod<bool>('pinShortcut', {
        'id': id,
        'shortLabel': tool.title,
        'longLabel': tool.title,
        'uri': uri,
        'iconKey': iconKey,
      });
    } catch (_) {}
  }

  Future<void> _loadPreferences() async {
    final prefs = await SharedPreferences.getInstance();
    if (!mounted) return;

    final savedIsGridView = _hasUserToggledView
        ? null
        : prefs.getBool(_isGridViewKey);
    ToolCategory? savedCategory;
    if (!_hasUserSelectedCategory) {
      final rawCategory = prefs.getString(_selectedCategoryKey);
      if (rawCategory != null) {
        for (final category in ToolCategory.values) {
          if (category.name == rawCategory) {
            savedCategory = category;
            break;
          }
        }
      }
    }

    ToolSortOption? savedSortOption;
    if (!_hasUserSelectedSort) {
      final rawSort = prefs.getString(_sortOptionKey);
      if (rawSort != null) {
        for (final option in ToolSortOption.values) {
          if (option.name == rawSort) {
            savedSortOption = option;
            break;
          }
        }
      }
    }

    final savedSortReversed = _hasUserToggledSortDirection
        ? null
        : prefs.getBool(_sortReversedKey);

    Map<String, int>? savedLastUsed;
    final rawLastUsed = prefs.getString(_lastUsedKey);
    if (rawLastUsed != null && rawLastUsed.isNotEmpty) {
      try {
        final decoded = jsonDecode(rawLastUsed);
        if (decoded is Map<String, dynamic>) {
          savedLastUsed = {
            for (final entry in decoded.entries)
              if (entry.value is num) entry.key: (entry.value as num).toInt(),
          };
        }
      } catch (_) {}
    }

    if (savedIsGridView == null &&
        savedCategory == null &&
        savedSortOption == null &&
        savedSortReversed == null &&
        savedLastUsed == null) {
      return;
    }
    setState(() {
      if (savedIsGridView != null) _isGridView = savedIsGridView;
      if (savedCategory != null) _selectedCategory = savedCategory;
      if (savedSortOption != null) _sortOption = savedSortOption;
      if (savedSortReversed != null) _isSortReversed = savedSortReversed;
      if (savedLastUsed != null) {
        // Merge so any tool opened before _loadPreferences finished keeps its newer timestamp.
        _lastUsedTimestamps = {...savedLastUsed, ..._lastUsedTimestamps};
      }
    });
  }

  Future<void> _selectSortOption(ToolSortOption option) async {
    setState(() {
      _hasUserSelectedSort = true;
      _sortOption = option;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_sortOptionKey, option.name);
  }

  Future<void> _cycleSortOption() async {
    final options = ToolSortOption.values;
    final nextIndex = (options.indexOf(_sortOption) + 1) % options.length;
    await _selectSortOption(options[nextIndex]);
  }

  Future<void> _toggleSortDirection() async {
    final nextReversed = !_isSortReversed;
    setState(() {
      _hasUserToggledSortDirection = true;
      _isSortReversed = nextReversed;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_sortReversedKey, nextReversed);
  }

  Future<void> _openTool(ToolItem tool) async {
    final now = DateTime.now().millisecondsSinceEpoch;
    setState(() {
      _lastUsedTimestamps = {..._lastUsedTimestamps, tool.title: now};
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_lastUsedKey, jsonEncode(_lastUsedTimestamps));
    if (!mounted) return;
    await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => tool.destination),
    );
  }

  Future<void> _toggleViewPreference() async {
    final nextValue = !_isGridView;
    setState(() {
      _hasUserToggledView = true;
      _isGridView = nextValue;
    });
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(_isGridViewKey, nextValue);
  }

  Future<void> _selectCategory(ToolCategory? category) async {
    setState(() {
      _hasUserSelectedCategory = true;
      _selectedCategory = category;
    });
    final prefs = await SharedPreferences.getInstance();
    if (category == null) {
      await prefs.remove(_selectedCategoryKey);
    } else {
      await prefs.setString(_selectedCategoryKey, category.name);
    }
  }

  final List<ToolCategory> _categories = [
    ToolCategory.financeUtilities,
    ToolCategory.healthUtilities,
    ToolCategory.statusUtilities,
    ToolCategory.kitchenUtilities,
  ];

  List<ToolItem> get _allTools => [
    const ToolItem(
      title: 'HealthKeepr',
      subtitle: 'Private on-device health modules & OpenGym',
      category: ToolCategory.healthUtilities,
      icon: Icons.health_and_safety_rounded,
      destination: HealthKeeprHubScreen(),
      shortcutId: 'open_gym',
      shortcutUri: 'housekeepr://opengym',
      shortcutIconKey: 'open_gym',
    ),
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android)
      const ToolItem(
        title: 'Food Tracker',
        subtitle: 'Food scanner & daily macro log',
        category: ToolCategory.healthUtilities,
        icon: Icons.restaurant_rounded,
        destination: FoodTrackerScreen(),
      ),
    ToolItem(
      title: 'Personal Budget Contribution',
      subtitle: 'Calculate your left-over budget',
      category: ToolCategory.financeUtilities,
      icon: Icons.account_balance_wallet,
      destination: PersonalBudgetPage(),
    ),
    ToolItem(
      title: 'Medication Reminders',
      subtitle: 'Personal medication tracker & daily schedule',
      category: ToolCategory.statusUtilities,
      icon: Icons.medication_outlined,
      destination: const MedicationRemindersPage(),
      shortcutId: 'medications',
      shortcutUri: 'housekeepr://medications',
      shortcutIconKey: 'medications',
    ),
    ToolItem(
      title: 'Coffee Picker',
      subtitle: 'Spin for a coffee recipe and brew guide',
      category: ToolCategory.kitchenUtilities,
      icon: Icons.coffee,
      destination: CoffeePickerPage(householdId: widget.householdId),
      shortcutId: 'coffee',
      shortcutUri: 'housekeepr://coffee/recipe/latte',
      shortcutIconKey: 'coffee',
    ),
  ];

  List<ToolItem> get _filteredTools {
    final filtered = _selectedCategory == null
        ? List<ToolItem>.of(_allTools)
        : _allTools
              .where((tool) => tool.category == _selectedCategory)
              .toList();

    filtered.sort((a, b) {
      int comparison;
      if (_sortOption == ToolSortOption.lastUsed) {
        final aUsed = _lastUsedTimestamps[a.title] ?? 0;
        final bUsed = _lastUsedTimestamps[b.title] ?? 0;
        final byLastUsed = bUsed.compareTo(aUsed);
        comparison = byLastUsed != 0
            ? byLastUsed
            : a.title.toLowerCase().compareTo(b.title.toLowerCase());
      } else {
        comparison = a.title.toLowerCase().compareTo(b.title.toLowerCase());
      }
      return _isSortReversed ? -comparison : comparison;
    });
    return filtered;
  }

  List<PopupMenuEntry<ToolSortOption>> _buildSortMenuItems(ThemeData theme) {
    return ToolSortOption.values.map((option) {
      final isSelected = option == _sortOption;
      return PopupMenuItem<ToolSortOption>(
        value: option,
        child: Row(
          children: [
            Icon(
              isSelected ? Icons.check : Icons.sort,
              size: 18,
              color: isSelected
                  ? theme.colorScheme.primary
                  : theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: 8),
            Text(option.displayName),
          ],
        ),
      );
    }).toList();
  }

  Future<void> _showSortMenu(BuildContext anchorContext) async {
    final renderBox = anchorContext.findRenderObject() as RenderBox?;
    final overlay =
        Overlay.of(anchorContext).context.findRenderObject() as RenderBox?;
    if (renderBox == null || overlay == null) return;

    final offset = renderBox.localToGlobal(Offset.zero, ancestor: overlay);
    final position = RelativeRect.fromRect(
      offset & renderBox.size,
      Offset.zero & overlay.size,
    );

    final selected = await showMenu<ToolSortOption>(
      context: anchorContext,
      position: position,
      initialValue: _sortOption,
      items: _buildSortMenuItems(Theme.of(anchorContext)),
    );
    if (selected != null) {
      await _selectSortOption(selected);
    }
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final tools = _filteredTools;

    // Measure average title width using the same style we render titles with.
    final titleStyle = const TextStyle(
      fontWeight: FontWeight.bold,
      fontSize: 13,
    );
    double averageTitleWidth = 0;
    double width25Chars = 0;
    if (tools.isNotEmpty) {
      final painter = TextPainter(textDirection: TextDirection.ltr);
      double total = 0;
      for (final t in tools) {
        painter.text = TextSpan(text: t.title, style: titleStyle);
        painter.layout();
        total += painter.width;
      }
      averageTitleWidth = total / tools.length;

      // Measure width needed for 25 characters
      painter.text = TextSpan(text: 'a' * 25, style: titleStyle);
      painter.layout();
      width25Chars = painter.width;
      painter.dispose();
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Tools Library')),
      body: Column(
        children: [
          // Filter Chips
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
            child: Row(
              children: [
                FilterChip(
                  label: const Text('All'),
                  selected: _selectedCategory == null,
                  onSelected: (_) => _selectCategory(null),
                ),
                const SizedBox(width: 8),
                ..._categories.map((category) {
                  return Padding(
                    padding: const EdgeInsetsDirectional.only(
                      end: AppSpacing.inline,
                    ),
                    child: FilterChip(
                      label: Text(category.displayName),
                      selected: _selectedCategory == category,
                      onSelected: (selected) {
                        _selectCategory(selected ? category : null);
                      },
                    ),
                  );
                }),
              ],
            ),
          ),

          // Tools Count and View Toggle Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16.0),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    IconButton(
                      icon: Icon(
                        Icons.swap_vert,
                        size: 20,
                        color: theme.colorScheme.primary,
                      ),
                      tooltip: 'Reverse sort order',
                      visualDensity: VisualDensity.compact,
                      onPressed: _toggleSortDirection,
                    ),
                    if (ToolSortOption.values.length > 3)
                      PopupMenuButton<ToolSortOption>(
                        tooltip: 'Sort tools',
                        initialValue: _sortOption,
                        onSelected: _selectSortOption,
                        itemBuilder: (_) => _buildSortMenuItems(theme),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 4,
                            vertical: 8,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Text(
                                _sortOption.displayName,
                                style: TextStyle(
                                  color: theme.colorScheme.primary,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                              Icon(
                                Icons.arrow_drop_down,
                                size: 20,
                                color: theme.colorScheme.primary,
                              ),
                            ],
                          ),
                        ),
                      )
                    else
                      Builder(
                        builder: (sortButtonContext) => InkWell(
                          borderRadius: BorderRadius.circular(8),
                          onTap: _cycleSortOption,
                          onLongPress: () => _showSortMenu(sortButtonContext),
                          child: Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 8,
                            ),
                            child: Text(
                              _sortOption.displayName,
                              style: TextStyle(
                                color: theme.colorScheme.primary,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                IconButton(
                  icon: Icon(_isGridView ? Icons.view_list : Icons.grid_view),
                  onPressed: _toggleViewPreference,
                ),
              ],
            ),
          ),

          Expanded(
            child: LayoutBuilder(
              builder: (context, constraints) {
                final maxWidth = constraints.maxWidth;

                if (!_isGridView) {
                  return ListView.builder(
                    padding: EdgeInsets.fromLTRB(
                      16,
                      8,
                      16,
                      16 + MediaQuery.paddingOf(context).bottom,
                    ),
                    itemCount: tools.length,
                    itemBuilder: (context, index) {
                      final tool = tools[index];
                      return ToolLibraryCard(
                        tool: tool,
                        isGrid: false,
                        onTap: () => _openTool(tool),
                        onPinShortcut:
                            (_canPinShortcuts && tool.shortcutId != null)
                            ? () => _pinToolShortcut(tool)
                            : null,
                      );
                    },
                  );
                }

                const horizontalPadding = 16.0 * 2;
                const spacing = 16.0;
                final available = maxWidth - horizontalPadding;

                double mobileItemWidth = (available - (spacing * 2)) / 4.0;

                final maxDesiredWidth = width25Chars + 32.0;
                final averageDesired = averageTitleWidth + 32.0;

                final isWide = MediaQuery.of(context).size.width >= 640;
                var desiredItemWidth = isWide
                    ? averageDesired
                    : mobileItemWidth;

                desiredItemWidth = desiredItemWidth.clamp(0, maxDesiredWidth);

                const maxColumns = 3;
                final crossAxisCount =
                    (available / (desiredItemWidth + spacing)).floor().clamp(
                      1,
                      maxColumns,
                    );

                const extraVertical = 56.0;
                final childAspectRatio =
                    desiredItemWidth / (desiredItemWidth + extraVertical);

                return GridView.builder(
                  padding: EdgeInsets.fromLTRB(
                    16,
                    16,
                    16,
                    16 + MediaQuery.paddingOf(context).bottom,
                  ),
                  gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: crossAxisCount,
                    crossAxisSpacing: spacing,
                    mainAxisSpacing: spacing,
                    childAspectRatio: childAspectRatio,
                  ),
                  itemCount: tools.length,
                  itemBuilder: (context, index) {
                    final tool = tools[index];
                    return ToolLibraryCard(
                      tool: tool,
                      isGrid: true,
                      onTap: () => _openTool(tool),
                      onPinShortcut:
                          (_canPinShortcuts && tool.shortcutId != null)
                          ? () => _pinToolShortcut(tool)
                          : null,
                    );
                  },
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}
