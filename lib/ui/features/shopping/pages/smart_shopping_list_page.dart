import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:share_plus/share_plus.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../../../../core/extensions.dart';
import '../../../../core/grocery_parser.dart';
import '../../../../core/quantity_unit_formatter.dart';
import '../../../../cubits/shopping_cubit.dart';
import '../../../../generated/app_localizations.dart';
import '../../../../home_screen.dart';
import '../../../../models/grocery_category.dart';
import '../../../../models/grocery_item.dart';
import '../../../../services/app_haptics.dart';
import '../../../../services/firestore_sync_service.dart';
import '../../../../services/recipe_import_service.dart';
import '../../../../services/shopping_products_service.dart';
import '../../../common/widgets/bulk_import_confirmation_dialog.dart';
import '../../../common/widgets/bulk_import_dialog.dart';
import '../../../common/widgets/empty_state.dart';
import '../../../common/widgets/quantity_picker_dialog.dart';
import '../../../common/widgets/undo_toast.dart';
import '../widgets/recipe_import_dialog.dart';
import '../widgets/recipe_shopping_list_tile.dart';
import '../widgets/shopping_add_product_dialog.dart';
import '../widgets/shopping_edit_item_dialog.dart';
import '../widgets/shopping_list_item_tile.dart';
import 'recently_deleted_page.dart';

part 'smart_shopping_list_actions.dart';
part 'smart_shopping_list_sections.dart';

class SmartShoppingListPage extends StatefulWidget {
  const SmartShoppingListPage({super.key});

  @override
  State<SmartShoppingListPage> createState() => _SmartShoppingListPageState();
}

class _SmartShoppingListPageState extends State<SmartShoppingListPage> {
  static const String _completedExpandedKey = 'shopping_completed_expanded_v1';

  final TextEditingController _itemController = TextEditingController();
  final TextEditingController _ghostController = TextEditingController();
  final FocusNode _itemFocusNode = FocusNode();
  bool _showCategoryChips = false;
  bool _completedExpanded = true;
  bool _hasToggledCompletedExpanded = false;
  // Scroll FAB state
  final ScrollController _scrollController = ScrollController();
  bool _showScrollDownFab = false;
  bool _showScrollUpFab = false;
  bool _canPinShortcuts = false;
  bool _wakelockEnabled = false;
  static const Duration _fabAnimDur = Duration(milliseconds: 200);
  static const MethodChannel _shortcutsChannel = MethodChannel(
    'housekeepr/shortcuts',
  );

  @override
  void initState() {
    super.initState();
    _itemController.addListener(_onTextChanged);
    _scrollController.addListener(_onScroll);
    HomeScreen.focusShoppingQuickAddNotifier.addListener(_onFocusQuickAdd);
    if (context.read<ShoppingCubit>().state.aisleModeEnabled) {
      _wakelockEnabled = true;
      WakelockPlus.enable();
    }
    _loadCompletedExpandedPreference();
    _checkPinShortcutSupport();
    WidgetsBinding.instance.addPostFrameCallback((_) => _updateFabVisibility());
  }

  void _onFocusQuickAdd() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _itemFocusNode.requestFocus();
      }
    });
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

  Future<void> _pinShoppingShortcut(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    try {
      await _shortcutsChannel.invokeMethod<bool>('pinShortcut', {
        'id': 'shopping_list',
        'shortLabel': l10n.shoppingList,
        'longLabel': l10n.shoppingList,
        'uri': 'housekeepr://shopping/quick-add',
        'iconKey': 'shopping',
      });
    } catch (_) {}
  }

  Future<void> _loadCompletedExpandedPreference() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (!mounted || _hasToggledCompletedExpanded) return;
      final saved = prefs.getBool(_completedExpandedKey);
      if (saved != null && saved != _completedExpanded) {
        setState(() => _completedExpanded = saved);
      }
    } catch (_) {}
  }

  Future<void> _toggleCompletedExpanded() async {
    final nextValue = !_completedExpanded;
    setState(() {
      _hasToggledCompletedExpanded = true;
      _completedExpanded = nextValue;
    });
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(_completedExpandedKey, nextValue);
    } catch (_) {}
  }

  void _syncGhostController(String? suggested) {
    final currentText = _itemController.text;
    final currentLower = currentText.toLowerCase();
    final suggestionLower = suggested?.toLowerCase();
    if (suggested != null &&
        currentLower.isNotEmpty &&
        suggestionLower != null &&
        suggestionLower.startsWith(currentLower)) {
      final targetGhost =
          currentText + suggested.substring(currentLower.length);
      if (_ghostController.text != targetGhost) {
        _ghostController.text = targetGhost;
      }
    } else if (_ghostController.text.isNotEmpty) {
      _ghostController.clear();
    }
  }

  void _onTextChanged() {
    final cubit = context.read<ShoppingCubit>();
    cubit.updateDraftText(_itemController.text);
    _syncGhostController(cubit.state.suggestedText);
  }

  @override
  void dispose() {
    HomeScreen.focusShoppingQuickAddNotifier.removeListener(_onFocusQuickAdd);
    _itemController.removeListener(_onTextChanged);
    _itemController.dispose();
    _ghostController.dispose();
    _itemFocusNode.dispose();
    _scrollController.dispose();
    // Disable wake lock when leaving the page if it was enabled
    if (_wakelockEnabled) {
      WakelockPlus.disable();
    }
    super.dispose();
  }

  void _onScroll() {
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    final offset = _scrollController.offset;

    // If there's nothing to scroll, hide both
    if (max <= 0) {
      if (_showScrollDownFab || _showScrollUpFab) {
        setState(() {
          _showScrollDownFab = false;
          _showScrollUpFab = false;
        });
      }
      return;
    }

    final atBottom = offset >= (max - 24.0);

    if (atBottom) {
      if (!_showScrollUpFab || _showScrollDownFab) {
        setState(() {
          _showScrollUpFab = true;
          _showScrollDownFab = false;
        });
      }
    } else {
      if (!_showScrollDownFab || _showScrollUpFab) {
        setState(() {
          _showScrollDownFab = true;
          _showScrollUpFab = false;
        });
      }
    }
  }

  void _updateFabVisibility() {
    if (!_scrollController.hasClients) return;
    final max = _scrollController.position.maxScrollExtent;
    final offset = _scrollController.offset;
    if (max > 50 && offset < (max - 24.0)) {
      setState(() {
        _showScrollDownFab = true;
        _showScrollUpFab = false;
      });
    } else {
      setState(() {
        _showScrollDownFab = false;
        _showScrollUpFab = false;
      });
    }
  }

  void _addItem() {
    final rawText = _itemController.text.trim();
    if (rawText.isEmpty) return;

    if (RecipeImportService.isRecipeUrl(rawText)) {
      _importRecipe(context, initialUrl: rawText);
      return;
    }

    final cubit = context.read<ShoppingCubit>();
    final parsed = GroceryParser.parseLine(rawText);
    if (parsed.name.isEmpty) return;

    final category = cubit.state.manualCategoryOverride
        ? cubit.state.selectedCategory
        : parsed.category;

    cubit.addItem(
      parsed.name,
      note: parsed.note,
      quantity: parsed.hasExplicitQuantity ? parsed.quantity : null,
      unit: parsed.hasExplicitQuantity ? parsed.unit : null,
      category: category,
    );
    AppHaptics.instance.confirm();

    _itemController.clear();
    _itemFocusNode.requestFocus();
  }

  void _setShowCategoryChips(bool value) {
    setState(() => _showCategoryChips = value);
  }

  @override
  Widget build(BuildContext context) {
    final isMobile = MediaQuery.of(context).size.width < 600;
    final l10n = AppLocalizations.of(context);

    return BlocListener<ShoppingCubit, ShoppingState>(
      listenWhen: (prev, curr) =>
          prev.aisleModeEnabled != curr.aisleModeEnabled,
      listener: (context, state) {
        if (state.aisleModeEnabled) {
          _wakelockEnabled = true;
          WakelockPlus.enable();
        } else if (_wakelockEnabled) {
          _wakelockEnabled = false;
          WakelockPlus.disable();
        }
      },
      child: Scaffold(
        resizeToAvoidBottomInset: true,
        appBar: AppBar(
          title: Text(l10n.shoppingList),
          elevation: 0,
          actions: [
            BlocBuilder<ShoppingCubit, ShoppingState>(
              buildWhen: (prev, curr) => prev.items != curr.items,
              builder: (context, state) {
                final checkedCount = state.items.where((i) => i.checked).length;
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  child: Center(
                    child: Text(
                      '${state.items.length - checkedCount}',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                  ),
                );
              },
            ),
            BlocBuilder<ShoppingCubit, ShoppingState>(
              buildWhen: (prev, curr) =>
                  prev.items != curr.items ||
                  prev.aisleModeEnabled != curr.aisleModeEnabled ||
                  prev.flatViewEnabled != curr.flatViewEnabled ||
                  prev.recentlyDeleted != curr.recentlyDeleted,
              builder: (context, state) {
                final hasChecked = state.items.any((i) => i.checked);
                final hasUnchecked = state.items.any((i) => !i.checked);
                return PopupMenuButton(
                  onSelected: (value) async {
                    if (value == 'clear') {
                      unawaited(_clearCheckedWithUndo(context));
                    } else if (value == 'share') {
                      _shareList(context, state);
                    } else if (value == 'recentlyDeleted') {
                      _openRecentlyDeleted(context);
                    } else if (value == 'addProduct') {
                      unawaited(_openAddProductDialog(context));
                    } else if (value == 'pin') {
                      await _pinShoppingShortcut(context);
                    } else if (value == 'mode') {
                      if (state.aisleModeEnabled) {
                        AppHaptics.instance.toggleOff();
                      } else {
                        AppHaptics.instance.toggleOn();
                      }
                      context.read<ShoppingCubit>().toggleAisleMode();
                    } else if (value == 'flat') {
                      context.read<ShoppingCubit>().toggleFlatView();
                    } else if (value == 'refresh') {
                      final messenger = ScaffoldMessenger.of(context);
                      final syncService =
                          RepositoryProvider.of<FirestoreSyncService>(context);
                      final cubit = context.read<ShoppingCubit>();
                      try {
                        await cubit.reloadItemsFromServer(syncService);
                        messenger.showSnackBar(
                          SnackBar(content: Text(l10n.shoppingListReloaded)),
                        );
                      } catch (e) {
                        messenger.showSnackBar(
                          SnackBar(content: Text(l10n.failedToReload('$e'))),
                        );
                      }
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'mode',
                      child: Row(
                        children: [
                          Icon(
                            state.aisleModeEnabled
                                ? Icons.check_box
                                : Icons.check_box_outline_blank,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            state.aisleModeEnabled
                                ? l10n.aisleModeOn
                                : l10n.aisleModeOff,
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'flat',
                      child: Row(
                        children: [
                          Icon(
                            state.flatViewEnabled
                                ? Icons.check_box
                                : Icons.check_box_outline_blank,
                            size: 20,
                          ),
                          const SizedBox(width: 8),
                          Text(
                            state.flatViewEnabled
                                ? l10n.flatViewOn
                                : l10n.flatViewOff,
                          ),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'refresh',
                      child: Row(
                        children: [
                          const Icon(Icons.refresh, size: 20),
                          const SizedBox(width: 8),
                          Text(l10n.forceReload),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'share',
                      enabled: hasUnchecked,
                      child: Row(
                        children: [
                          const Icon(Icons.share, size: 20),
                          const SizedBox(width: 8),
                          Text(l10n.shareList),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'clear',
                      enabled: hasChecked,
                      child: Row(
                        children: [
                          const Icon(Icons.clear_all, size: 20),
                          const SizedBox(width: 8),
                          Text(l10n.clearCheckedItems),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'recentlyDeleted',
                      child: Row(
                        children: [
                          const Icon(Icons.restore_from_trash, size: 20),
                          const SizedBox(width: 8),
                          Text(l10n.recentlyDeleted),
                          if (state.recentlyDeleted.isNotEmpty) ...[
                            const SizedBox(width: 8),
                            Badge(
                              label: Text('${state.recentlyDeleted.length}'),
                            ),
                          ],
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'addProduct',
                      child: Row(
                        children: [
                          const Icon(Icons.library_add, size: 20),
                          const SizedBox(width: 8),
                          Text(l10n.addProductToDatabase),
                        ],
                      ),
                    ),
                    if (_canPinShortcuts)
                      PopupMenuItem(
                        value: 'pin',
                        child: Row(
                          children: [
                            const Icon(
                              Icons.add_to_home_screen_outlined,
                              size: 20,
                            ),
                            const SizedBox(width: 8),
                            Text(l10n.pinShoppingList),
                          ],
                        ),
                      ),
                  ],
                );
              },
            ),
          ],
        ),
        body: GestureDetector(
          behavior: HitTestBehavior.translucent,
          onTap: () => FocusScope.of(context).unfocus(),
          child: SafeArea(
            bottom: false,
            child: Column(
              children: [
                // Quick Add Section
                _buildQuickAddSection(context, isMobile),
                const SizedBox(height: 8),

                // Shopping List
                Expanded(
                  child: BlocBuilder<ShoppingCubit, ShoppingState>(
                    buildWhen: (prev, curr) =>
                        prev.items != curr.items ||
                        prev.flatViewEnabled != curr.flatViewEnabled ||
                        prev.aisleModeEnabled != curr.aisleModeEnabled,
                    builder: (context, state) {
                      if (state.items.isEmpty) {
                        return RefreshIndicator(
                          onRefresh: () async {
                            try {
                              final syncService =
                                  RepositoryProvider.of<FirestoreSyncService>(
                                    context,
                                  );
                              await context
                                  .read<ShoppingCubit>()
                                  .reloadItemsFromServer(syncService);
                            } catch (e) {
                              if (context.mounted) {
                                ScaffoldMessenger.of(context).showSnackBar(
                                  SnackBar(
                                    content: Text(l10n.refreshFailed('$e')),
                                  ),
                                );
                              }
                            }
                          },
                          child: CustomScrollView(
                            physics: const AlwaysScrollableScrollPhysics(),
                            keyboardDismissBehavior:
                                ScrollViewKeyboardDismissBehavior.onDrag,
                            slivers: [
                              SliverFillRemaining(
                                child: EmptyStateWidget(
                                  icon: Icons.shopping_cart_outlined,
                                  message: l10n.noItemsYet,
                                  subMessage: l10n.noItemsSubMessage,
                                ),
                              ),
                            ],
                          ),
                        );
                      }

                      // Partition recipe child ingredients from top-level items
                      final childrenByRecipeId = <String, List<GroceryItem>>{};
                      final topLevelItems = <GroceryItem>[];
                      for (final item in state.items) {
                        if (item.parentRecipeId != null) {
                          childrenByRecipeId
                              .putIfAbsent(item.parentRecipeId!, () => [])
                              .add(item);
                        } else {
                          topLevelItems.add(item);
                        }
                      }
                      for (final children in childrenByRecipeId.values) {
                        children.sort((a, b) {
                          if (a.checked != b.checked) {
                            return a.checked ? 1 : -1;
                          }
                          return a.createdAt.compareTo(b.createdAt);
                        });
                      }

                      final uncheckedItems = topLevelItems
                          .where((i) => !i.checked)
                          .toList();
                      final checkedItems = topLevelItems
                          .where((i) => i.checked)
                          .toList();

                      final uncheckedRecipes = uncheckedItems
                          .where((i) => i.isRecipe)
                          .toList();
                      final uncheckedStandalone = uncheckedItems
                          .where((i) => !i.isRecipe)
                          .toList();

                      final categories = <GroceryCategory, List<GroceryItem>>{};
                      for (final item in uncheckedStandalone) {
                        categories.putIfAbsent(item.category, () => []);
                        categories[item.category]!.add(item);
                      }

                      // For flat view: sort by creation time (newest first)
                      final flatSortedItems = List<GroceryItem>.from(
                        uncheckedItems,
                      )..sort((a, b) => b.createdAt.compareTo(a.createdAt));

                      return RefreshIndicator(
                        onRefresh: () async {
                          try {
                            final syncService =
                                RepositoryProvider.of<FirestoreSyncService>(
                                  context,
                                );
                            await context
                                .read<ShoppingCubit>()
                                .reloadItemsFromServer(syncService);
                          } catch (e) {
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(l10n.refreshFailed('$e')),
                                ),
                              );
                            }
                          }
                        },
                        child: Stack(
                          children: [
                            NotificationListener<ScrollNotification>(
                              onNotification: (notification) {
                                if (notification is ScrollStartNotification ||
                                    notification is UserScrollNotification) {
                                  FocusScope.of(context).unfocus();
                                }
                                return false;
                              },
                              child: CustomScrollView(
                                controller: _scrollController,
                                physics: const AlwaysScrollableScrollPhysics(),
                                keyboardDismissBehavior:
                                    ScrollViewKeyboardDismissBehavior.onDrag,
                                slivers: [
                                  // Unchecked items - flat or grouped
                                  if (state.flatViewEnabled)
                                    // Flat view: single list without category headers
                                    SliverList(
                                      delegate: SliverChildBuilderDelegate((
                                        context,
                                        index,
                                      ) {
                                        final item = flatSortedItems[index];
                                        return _buildTileForItem(
                                          context,
                                          item,
                                          childrenByRecipeId,
                                          state.aisleModeEnabled,
                                        );
                                      }, childCount: flatSortedItems.length),
                                    )
                                  else ...[
                                    // Dedicated Recipes section at top in Category View
                                    if (uncheckedRecipes.isNotEmpty)
                                      _buildRecipesSection(
                                        context,
                                        uncheckedRecipes,
                                        childrenByRecipeId,
                                        state.aisleModeEnabled,
                                      ),
                                    // Grouped by category
                                    ...categories.entries.map((entry) {
                                      final category = entry.key;
                                      final items = entry.value;
                                      return _buildCategorySection(
                                        context,
                                        category,
                                        items,
                                        state.aisleModeEnabled,
                                      );
                                    }),
                                  ],

                                  // Checked items section
                                  if (checkedItems.isNotEmpty)
                                    SliverToBoxAdapter(
                                      child: Padding(
                                        padding: const EdgeInsets.only(top: 16),
                                        child: _buildCompletedHeader(
                                          checkedItems.length,
                                        ),
                                      ),
                                    ),
                                  if (checkedItems.isNotEmpty &&
                                      _completedExpanded)
                                    SliverList(
                                      delegate: SliverChildBuilderDelegate(
                                        (context, index) => _buildTileForItem(
                                          context,
                                          checkedItems[index],
                                          childrenByRecipeId,
                                          state.aisleModeEnabled,
                                          initiallyExpanded: false,
                                        ),
                                        childCount: checkedItems.length,
                                      ),
                                    ),
                                  if (checkedItems.isNotEmpty &&
                                      _completedExpanded)
                                    SliverToBoxAdapter(
                                      child: Padding(
                                        padding: const EdgeInsets.fromLTRB(
                                          16,
                                          12,
                                          16,
                                          4,
                                        ),
                                        child: Center(
                                          child: OutlinedButton.icon(
                                            onPressed: () =>
                                                _uncheckAllWithUndo(context),
                                            icon: const Icon(
                                              Icons.remove_done,
                                              size: 18,
                                            ),
                                            label: Text(l10n.uncheckAll),
                                          ),
                                        ),
                                      ),
                                    ),
                                  const SliverSafeArea(
                                    top: false,
                                    left: false,
                                    right: false,
                                    sliver: SliverToBoxAdapter(
                                      child: SizedBox(height: 16),
                                    ),
                                  ),
                                ],
                              ),
                            ),

                            // Scroll Down FAB (appears when not at bottom)
                            Positioned(
                              right: 16,
                              bottom: 16 + MediaQuery.paddingOf(context).bottom,
                              child: IgnorePointer(
                                ignoring: !_showScrollDownFab,
                                child: AnimatedSlide(
                                  duration: _fabAnimDur,
                                  offset: _showScrollDownFab
                                      ? Offset.zero
                                      : const Offset(0, 1),
                                  child: AnimatedOpacity(
                                    duration: _fabAnimDur,
                                    opacity: _showScrollDownFab ? 1.0 : 0.0,
                                    child: FloatingActionButton(
                                      heroTag: 'scrollDownFab',
                                      onPressed: () async {
                                        if (!_scrollController.hasClients) {
                                          return;
                                        }
                                        setState(
                                          () => _showScrollDownFab = false,
                                        );
                                        await _scrollController.animateTo(
                                          _scrollController
                                              .position
                                              .maxScrollExtent,
                                          duration: const Duration(
                                            milliseconds: 420,
                                          ),
                                          curve: Curves.easeOut,
                                        );
                                        if (context.mounted &&
                                            _scrollController.hasClients) {
                                          final position =
                                              _scrollController.position;
                                          final max = position.maxScrollExtent;
                                          final atBottom =
                                              max > 0 &&
                                              position.pixels >= (max - 24.0);
                                          setState(() {
                                            _showScrollUpFab = atBottom;
                                            _showScrollDownFab =
                                                max > 0 && !atBottom;
                                          });
                                        }
                                      },
                                      child: const Icon(Icons.arrow_downward),
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            // Scroll Up FAB (appears when at bottom)
                            Positioned(
                              right: 16,
                              bottom: 16 + MediaQuery.paddingOf(context).bottom,
                              child: IgnorePointer(
                                ignoring: !_showScrollUpFab,
                                child: AnimatedSlide(
                                  duration: _fabAnimDur,
                                  offset: _showScrollUpFab
                                      ? Offset.zero
                                      : const Offset(0, 1),
                                  child: AnimatedOpacity(
                                    duration: _fabAnimDur,
                                    opacity: _showScrollUpFab ? 1.0 : 0.0,
                                    child: FloatingActionButton(
                                      heroTag: 'scrollUpFab',
                                      onPressed: () async {
                                        if (!_scrollController.hasClients) {
                                          return;
                                        }
                                        setState(
                                          () => _showScrollUpFab = false,
                                        );
                                        await _scrollController.animateTo(
                                          0.0,
                                          duration: const Duration(
                                            milliseconds: 420,
                                          ),
                                          curve: Curves.easeOut,
                                        );
                                        if (context.mounted &&
                                            _scrollController.hasClients) {
                                          setState(() {
                                            _showScrollDownFab =
                                                _scrollController
                                                    .position
                                                    .maxScrollExtent >
                                                50;
                                            _showScrollUpFab = false;
                                          });
                                        }
                                      },
                                      child: const Icon(Icons.arrow_upward),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
