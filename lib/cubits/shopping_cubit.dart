import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../core/grocery_parser.dart';

import '../models/grocery_category.dart';
import '../models/grocery_item.dart';
import '../repositories/grocery_repository.dart';
import '../services/firestore_sync_service.dart';
import '../services/shopping_products_service.dart';
import '../services/write_queue.dart';

part 'shopping_cubit_helpers.dart';
part 'shopping_state.dart';

class ShoppingCubit extends Cubit<ShoppingState> {
  /// How long soft-deleted items stay in "Recently Deleted" before they are
  /// permanently purged.
  static const Duration deletedRetention = Duration(days: 7);

  /// How often expired soft-deleted items are purged while the app is open.
  static const Duration purgeInterval = Duration(hours: 1);

  static const String _aisleModeKey = 'shopping_aisle_mode_v1';
  static const String _flatViewKey = 'shopping_flat_view_v1';

  final GroceryRepository _repository;
  WriteQueue? _writeQueue;
  Future<void>? initializationFuture;
  Timer? _purgeTimer;
  bool _hasToggledAisleMode = false;
  bool _hasToggledFlatView = false;

  /// Ids for which a remote hard-delete has already been enqueued during this
  /// session, to avoid flooding the queue while snapshots catch up.
  final Set<String> _purgeEnqueuedIds = {};

  /// Public access to the underlying repository (used by WidgetService for
  /// reconciling toggle actions from the home-screen widget).
  GroceryRepository get repository => _repository;

  ShoppingCubit(this._repository) : super(ShoppingState.initial()) {
    initializationFuture = _load();
    _purgeTimer = Timer.periodic(
      purgeInterval,
      (_) => purgeExpiredDeletedItems(),
    );
  }

  @override
  Future<void> close() {
    _purgeTimer?.cancel();
    _purgeTimer = null;
    return super.close();
  }

  /// Soft-deleted items older than [deletedRetention] whose remote deletion
  /// has not yet been enqueued because the write queue was not attached.
  final Set<String> _pendingRemotePurgeIds = {};

  void attachWriteQueue(WriteQueue queue) {
    _writeQueue = queue;
    if (_pendingRemotePurgeIds.isNotEmpty) {
      final pending = _pendingRemotePurgeIds.toList();
      _pendingRemotePurgeIds.clear();
      _enqueueRemotePurgeBatch(pending);
    }
    // Now that remote deletes can actually be enqueued, purge again.
    purgeExpiredDeletedItems();
  }

  Future<void> reloadItems() async {
    return _load();
  }

  /// Hard reloads shopping assets directly from the network nodes while preserving pending local writes.
  Future<void> reloadItemsFromServer(FirestoreSyncService syncService) async {
    try {
      // 1. Fetch fresh list from server first (guarantees we don't mutate storage on network failure)
      final remoteFreshList = await syncService.forceFetchRemoteState();
      if (isClosed) return;

      // 2. Preserve locally pending items that have not synced yet.
      final pendingIds =
          _writeQueue?.getPendingGroceryIds() ?? const <String>{};
      final pendingLocalById = <String, GroceryItem>{
        for (final item in _repository.loadItems())
          if (pendingIds.contains(item.id)) item.id: item,
      };

      final mergedById = <String, GroceryItem>{
        for (final item in remoteFreshList) item.id: item,
      };
      for (final entry in pendingLocalById.entries) {
        final remoteItem = mergedById[entry.key];
        if (remoteItem == null || !_isRemoteNewer(remoteItem, entry.value)) {
          mergedById[entry.key] = entry.value;
        }
      }
      final mergedList = mergedById.values.toList();

      // 3. Overwrite local records first (never clearAll() before overwriteAll() succeeds).
      await _repository.overwriteAll(mergedList);
      final staleIds = _repository
          .loadItems()
          .map((i) => i.id)
          .where((id) => !mergedById.containsKey(id))
          .toList();
      for (final id in staleIds) {
        await _repository.deleteItem(id);
      }

      if (isClosed) return;
      _emitSortedState(mergedList);
    } catch (e) {
      rethrow;
    }
  }

  Future<void> _load() async {
    final items = _repository.loadItems();
    _emitSortedState(items);
    await _loadViewPreferences();
    await purgeExpiredDeletedItems();
  }

  Future<void> _loadViewPreferences() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (isClosed) return;
      final savedAisleMode = _hasToggledAisleMode
          ? null
          : prefs.getBool(_aisleModeKey);
      final savedFlatView = _hasToggledFlatView
          ? null
          : prefs.getBool(_flatViewKey);
      if (savedAisleMode == null && savedFlatView == null) return;
      emit(
        state.copyWith(
          aisleModeEnabled: savedAisleMode ?? state.aisleModeEnabled,
          flatViewEnabled: savedFlatView ?? state.flatViewEnabled,
        ),
      );
    } catch (_) {}
  }

  Future<void> _saveBoolPreference(String key, bool value) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setBool(key, value);
    } catch (_) {}
  }

  /// Synchronizes incoming records with local state data using deterministic
  /// `serverVersion`-first / UTC-`updatedAt` LWW evaluation.
  Future<void> syncRemoteItems(List<GroceryItem> remoteItems) async {
    final localItems = _repository.loadItems();
    final localSnapshotById = <String, GroceryItem>{
      for (final item in localItems) item.id: item,
    };
    final remoteById = <String, GroceryItem>{
      for (final item in remoteItems) item.id: item,
    };
    final pendingIds = _writeQueue?.getPendingGroceryIds() ?? const <String>{};

    final mergedItemsById = <String, GroceryItem>{};
    final idsToDelete = <String>[];

    // Keep local items that still exist remotely or have pending local writes.
    // Synced items absent from the authoritative remote snapshot were
    // permanently deleted on another device.
    for (final localItem in localItems) {
      if (remoteById.containsKey(localItem.id) ||
          pendingIds.contains(localItem.id)) {
        mergedItemsById[localItem.id] = localItem;
      } else {
        idsToDelete.add(localItem.id);
      }
    }

    for (final remoteItem in remoteItems) {
      final localItem = mergedItemsById[remoteItem.id];

      if (localItem == null || _isRemoteNewer(remoteItem, localItem)) {
        mergedItemsById[remoteItem.id] = remoteItem;
      }
      // If local is newer, keep local. The write queue will eventually update the server.
    }

    // Drop tombstones that are past the retention window (and purge them
    // remotely) instead of re-inserting them locally.
    final expiredIds = mergedItemsById.values
        .where(isExpiredTombstone)
        .map((i) => i.id)
        .toList();
    for (final id in expiredIds) {
      mergedItemsById.remove(id);
      idsToDelete.add(id);
    }
    _enqueueRemotePurgeBatch(expiredIds);

    // Avoid overwriting concurrent local mutations while deleting stale rows.
    final currentPendingIds = _writeQueue?.getPendingGroceryIds() ?? pendingIds;
    final currentLocalById = <String, GroceryItem>{
      for (final item in _repository.loadItems()) item.id: item,
    };
    for (final id in idsToDelete) {
      final current = currentLocalById[id];
      if (current == null) continue;
      final before = localSnapshotById[id];
      final changedConcurrently =
          before == null ||
          current.updatedAt.toUtc().isAfter(before.updatedAt.toUtc()) ||
          currentPendingIds.contains(id);
      if (changedConcurrently) {
        mergedItemsById[id] = current;
      } else {
        await _repository.deleteItem(id);
      }
    }

    // Preserve any items added or updated concurrently during awaits.
    for (final item in _repository.loadItems()) {
      final before = localSnapshotById[item.id];
      if (before == null ||
          item.updatedAt.toUtc().isAfter(before.updatedAt.toUtc())) {
        mergedItemsById[item.id] = item;
      }
    }

    final mergedItems = mergedItemsById.values.toList();
    await _repository.saveItems(mergedItems);
    if (isClosed) return;
    _emitSortedState(_repository.loadItems());
  }

  /// The moment a tombstone was deleted (legacy tombstones without
  /// `deletedAt` fall back to `updatedAt`).
  static DateTime deletedMoment(GroceryItem item) =>
      item.deletedAt ?? item.updatedAt;

  /// Whether [item] is a tombstone older than [deletedRetention].
  static bool isExpiredTombstone(GroceryItem item, {DateTime? now}) {
    if (!item.isDeleted) return false;
    final cutoff = (now ?? DateTime.now()).subtract(deletedRetention);
    return deletedMoment(item).isBefore(cutoff);
  }

  /// Add a new grocery item
  Future<void> addItem(
    String name, {
    String? note,
    GroceryCategory? category,
    double? quantity,
    String? unit,
  }) async {
    final normalizedName = _normalizeItemName(name);
    final hasExplicitQtyOrUnit = quantity != null || unit != null;
    final usualQtyUnit = (!hasExplicitQtyOrUnit && normalizedName.isNotEmpty)
        ? ShoppingProductsService.instance.getUsualQuantityAndUnit(
            normalizedName,
          )
        : null;
    final finalQuantity = _sanitizeQuantity(
      quantity ?? usualQtyUnit?.quantity ?? 1.0,
    );
    final finalUnit = unit ?? (quantity == null ? usualQtyUnit?.unit : null);

    // Check for existing standalone item with matching unit to merge
    if (normalizedName.isNotEmpty) {
      final existingIndex = state.items.indexWhere(
        (i) =>
            !i.isRecipe &&
            i.parentRecipeId == null &&
            _normalizeItemName(i.name).toLowerCase() ==
                normalizedName.toLowerCase() &&
            _unitsMatchForMerge(i.unit, finalUnit),
      );

      if (existingIndex != -1) {
        final previousItems = List<GroceryItem>.from(state.items);
        final existingItem = state.items[existingIndex];
        // Merge: Increment quantity and uncheck if checked
        final updatedItem = existingItem.copyWith(
          quantity: _sanitizeQuantity(existingItem.quantity + finalQuantity),
          unit: existingItem.unit ?? finalUnit,
          note: note ?? existingItem.note,
          category: (category != null && category != GroceryCategory.other)
              ? category
              : existingItem.category,
          checked: false,
          checkedAt: null,
          updatedAt: DateTime.now(),
        );

        final items = List<GroceryItem>.from(state.items);
        items[existingIndex] = updatedItem;

        _emitSortedState(items, preserveRecentlyDeleted: true);
        await _persist(updatedItem, rollbackItems: previousItems);
        return;
      }
    }

    // Auto-categorize if not provided or 'other'
    GroceryCategory finalCategory = category ?? state.selectedCategory;
    if (finalCategory == GroceryCategory.other) {
      final learned = ShoppingProductsService.instance.getCategoryForProduct(
        normalizedName,
      );
      if (learned != null) {
        finalCategory = learned;
      }
    }

    final previousItems = List<GroceryItem>.from(state.items);
    final newItem = GroceryItem(
      id: const Uuid().v4(),
      name: normalizedName,
      note: note,
      quantity: finalQuantity,
      unit: finalUnit,
      category: finalCategory,
      createdAt: DateTime.now(),
      updatedAt: DateTime.now(),
    );

    final items = List<GroceryItem>.from(state.items)..add(newItem);
    _emitSortedState(items, preserveRecentlyDeleted: true);
    await _persist(newItem, rollbackItems: previousItems);

    // Learn explicit category / quantity / unit usage
    if (finalCategory != GroceryCategory.other || hasExplicitQtyOrUnit) {
      await ShoppingProductsService.instance.learnProductUsage(
        normalizedName,
        category: finalCategory != GroceryCategory.other ? finalCategory : null,
        quantity: hasExplicitQtyOrUnit ? finalQuantity : null,
        unit: hasExplicitQtyOrUnit ? finalUnit : null,
        weight: 1,
      );
      if (isClosed) return;
    }
  }

  /// Bulk add multiple grocery items in a single local save and remote batch.
  Future<void> addItems(List<ParsedGroceryItem> parsedItems) async {
    if (parsedItems.isEmpty) return;
    final now = DateTime.now();
    const uuid = Uuid();
    final previousRepoItems = List<GroceryItem>.from(_repository.loadItems());
    final allRepoItems = List<GroceryItem>.from(previousRepoItems);

    final changedItems = <GroceryItem>[];
    final toLearn =
        <
          ({
            String name,
            GroceryCategory? category,
            double? quantity,
            String? unit,
          })
        >[];

    for (var idx = 0; idx < parsedItems.length; idx++) {
      final parsed = parsedItems[idx];
      final normalizedName = _normalizeItemName(parsed.name);
      final hasExplicitQtyOrUnit =
          parsed.hasExplicitQuantity || parsed.unit != null;
      final usualQtyUnit = (!hasExplicitQtyOrUnit && normalizedName.isNotEmpty)
          ? ShoppingProductsService.instance.getUsualQuantityAndUnit(
              normalizedName,
            )
          : null;
      final finalQuantity = hasExplicitQtyOrUnit
          ? _sanitizeQuantity(parsed.quantity)
          : _sanitizeQuantity(usualQtyUnit?.quantity ?? parsed.quantity);
      final finalUnit = parsed.unit ?? usualQtyUnit?.unit;

      if (normalizedName.isNotEmpty) {
        final existingIdx = allRepoItems.indexWhere(
          (i) =>
              !i.isDeleted &&
              !i.isRecipe &&
              i.parentRecipeId == null &&
              _normalizeItemName(i.name).toLowerCase() ==
                  normalizedName.toLowerCase() &&
              _unitsMatchForMerge(i.unit, finalUnit),
        );
        if (existingIdx != -1) {
          final existingItem = allRepoItems[existingIdx];
          final updatedItem = existingItem.copyWith(
            quantity: _sanitizeQuantity(existingItem.quantity + finalQuantity),
            unit: existingItem.unit ?? finalUnit,
            note: parsed.note ?? existingItem.note,
            category: (parsed.category != GroceryCategory.other)
                ? parsed.category
                : existingItem.category,
            checked: false,
            checkedAt: null,
            updatedAt: now,
          );
          allRepoItems[existingIdx] = updatedItem;
          changedItems.add(updatedItem);
          continue;
        }
      }

      var finalCategory = parsed.category;
      if (finalCategory == GroceryCategory.other) {
        final learned = ShoppingProductsService.instance.getCategoryForProduct(
          normalizedName,
        );
        if (learned != null) finalCategory = learned;
      }
      if (finalCategory != GroceryCategory.other || hasExplicitQtyOrUnit) {
        toLearn.add((
          name: normalizedName,
          category: finalCategory != GroceryCategory.other
              ? finalCategory
              : null,
          quantity: hasExplicitQtyOrUnit ? finalQuantity : null,
          unit: hasExplicitQtyOrUnit ? finalUnit : null,
        ));
      }

      final newItem = GroceryItem(
        id: uuid.v4(),
        name: normalizedName,
        note: parsed.note,
        quantity: finalQuantity,
        unit: finalUnit,
        category: finalCategory,
        createdAt: now.add(Duration(milliseconds: idx)),
        updatedAt: now,
      );
      allRepoItems.add(newItem);
      changedItems.add(newItem);
    }

    if (changedItems.isEmpty) return;
    _emitSortedState(allRepoItems);
    await _saveAndEnqueueBatch(
      allRepoItems,
      changedItems,
      rollbackItems: previousRepoItems,
    );

    for (final entry in toLearn) {
      await ShoppingProductsService.instance.learnProductUsage(
        entry.name,
        category: entry.category,
        quantity: entry.quantity,
        unit: entry.unit,
        weight: 1,
      );
      if (isClosed) return;
    }
  }

  /// Add an imported recipe as a parent container with nested child ingredients.
  /// Child ingredients are kept isolated inside the recipe container and are
  /// not merged with standalone items or other recipes.
  Future<GroceryItem> addRecipe({
    required String title,
    required String url,
    String? sourceName,
    int? servings,
    String? imageUrl,
    required List<ParsedGroceryItem> ingredients,
  }) async {
    final now = DateTime.now();
    const uuid = Uuid();
    final recipeId = uuid.v4();
    final trimmedTitle = title.trim().isEmpty
        ? (sourceName ?? 'Recipe')
        : title.trim();

    final parentRecipe = GroceryItem(
      id: recipeId,
      name: trimmedTitle,
      quantity: 1.0,
      category: GroceryCategory.other,
      createdAt: now,
      updatedAt: now,
      isRecipe: true,
      recipeUrl: url.trim(),
      recipeSource: sourceName,
      recipeServings: servings,
      recipeImageUrl: imageUrl,
    );

    final createdItems = <GroceryItem>[parentRecipe];

    for (var i = 0; i < ingredients.length; i++) {
      final ing = ingredients[i];
      final normalizedName = _normalizeItemName(ing.name);
      if (normalizedName.isEmpty) continue;

      GroceryCategory finalCategory = ing.category;
      if (finalCategory == GroceryCategory.other) {
        final learned = ShoppingProductsService.instance.getCategoryForProduct(
          normalizedName,
        );
        if (learned != null) {
          finalCategory = learned;
        }
      }

      final childItem = GroceryItem(
        id: uuid.v4(),
        name: normalizedName,
        note: ing.note,
        quantity: ing.quantity,
        unit: ing.unit,
        category: finalCategory,
        createdAt: now.add(Duration(milliseconds: i + 1)),
        updatedAt: now,
        parentRecipeId: recipeId,
      );
      createdItems.add(childItem);
    }

    final previousItems = List<GroceryItem>.from(_repository.loadItems());
    final allItems = List<GroceryItem>.from(previousItems)
      ..addAll(createdItems);
    _emitSortedState(allItems);
    await _saveAndEnqueueBatch(
      allItems,
      createdItems,
      rollbackItems: previousItems,
    );

    return parentRecipe;
  }

  /// Toggle item checked status and apply bottom-sort.
  /// Toggling a recipe parent toggles all its children; toggling a child
  /// updates its parent recipe's checked state when all children are checked.
  Future<void> toggleItem(String id) async {
    final targetIndex = state.items.indexWhere((i) => i.id == id);
    if (targetIndex == -1) return;

    final target = state.items[targetIndex];
    final now = DateTime.now();
    final newChecked = !target.checked;
    final changedItems = <GroceryItem>[];

    List<GroceryItem> updatedActiveItems;

    if (target.isRecipe) {
      updatedActiveItems = state.items.map((item) {
        if (item.id == id || item.parentRecipeId == id) {
          final updated = item.copyWith(
            checked: newChecked,
            checkedAt: newChecked ? now : null,
            updatedAt: now,
          );
          changedItems.add(updated);
          return updated;
        }
        return item;
      }).toList();
    } else if (target.parentRecipeId != null) {
      final parentId = target.parentRecipeId!;
      final toggledItems = state.items.map((item) {
        if (item.id == id) {
          final updated = item.copyWith(
            checked: newChecked,
            checkedAt: newChecked ? now : null,
            updatedAt: now,
          );
          changedItems.add(updated);
          return updated;
        }
        return item;
      }).toList();

      final siblings = toggledItems
          .where((item) => item.parentRecipeId == parentId)
          .toList();
      final allChildrenChecked =
          siblings.isNotEmpty && siblings.every((item) => item.checked);

      updatedActiveItems = toggledItems.map((item) {
        if (item.id == parentId && item.checked != allChildrenChecked) {
          final updatedParent = item.copyWith(
            checked: allChildrenChecked,
            checkedAt: allChildrenChecked ? now : null,
            updatedAt: now,
          );
          changedItems.add(updatedParent);
          return updatedParent;
        }
        return item;
      }).toList();
    } else {
      updatedActiveItems = state.items.map((item) {
        if (item.id == id) {
          final updated = item.copyWith(
            checked: newChecked,
            checkedAt: newChecked ? now : null,
            updatedAt: now,
          );
          changedItems.add(updated);
          return updated;
        }
        return item;
      }).toList();
    }

    if (changedItems.isEmpty) return;

    // Merge active updates back with any soft-deleted tombstones in repository
    final previousRepoItems = List<GroceryItem>.from(_repository.loadItems());
    final changedById = {for (final item in changedItems) item.id: item};
    final allRepoItems = previousRepoItems.map((item) {
      return changedById[item.id] ?? item;
    }).toList();
    final itemsToSave = allRepoItems.isNotEmpty
        ? allRepoItems
        : updatedActiveItems;

    _emitSortedState(itemsToSave);
    await _saveAndEnqueueBatch(
      itemsToSave,
      changedItems,
      rollbackItems: previousRepoItems,
    );

    // Learn category, quantity, and unit for newly checked non-recipe items
    for (final changed in changedItems) {
      if (!changed.isRecipe && changed.checked && changed.name.isNotEmpty) {
        await ShoppingProductsService.instance.learnProductUsage(
          changed.name,
          category: changed.category != GroceryCategory.other
              ? changed.category
              : null,
          quantity: changed.quantity,
          unit: changed.unit,
          weight: 1,
        );
        if (isClosed) return;
      }
    }
  }

  /// Batch-toggle multiple items in a single local save and remote WriteBatch.
  /// Propagates checked state between recipe parents and their child ingredients
  /// (matching [toggleItem] semantics) and records product usage learning.
  Future<void> toggleItemsBatch(List<String> ids) async {
    if (ids.isEmpty) return;
    final idSet = ids.toSet();
    final now = DateTime.now();
    final previousRepoItems = List<GroceryItem>.from(_repository.loadItems());
    final byId = <String, GroceryItem>{
      for (final item in previousRepoItems) item.id: item,
    };
    final changedById = <String, GroceryItem>{};
    final affectedParentIds = <String>{};

    // 1. Toggle explicitly requested active items.
    for (final item in previousRepoItems) {
      if (item.isDeleted || !idSet.contains(item.id)) continue;
      final newChecked = !item.checked;
      final updated = item.copyWith(
        checked: newChecked,
        checkedAt: newChecked ? now : null,
        updatedAt: now,
      );
      byId[item.id] = updated;
      changedById[item.id] = updated;

      if (item.isRecipe) {
        // Propagate parent toggle to all active child ingredients.
        for (final child in previousRepoItems) {
          if (!child.isDeleted &&
              child.parentRecipeId == item.id &&
              !idSet.contains(child.id)) {
            final currentChild = byId[child.id]!;
            if (currentChild.checked != newChecked) {
              final updatedChild = currentChild.copyWith(
                checked: newChecked,
                checkedAt: newChecked ? now : null,
                updatedAt: now,
              );
              byId[child.id] = updatedChild;
              changedById[child.id] = updatedChild;
            }
          }
        }
      } else if (item.parentRecipeId != null) {
        affectedParentIds.add(item.parentRecipeId!);
      }
    }

    // 2. Reconcile affected recipe parents whose children were toggled.
    for (final parentId in affectedParentIds) {
      if (idSet.contains(parentId)) continue;
      final parent = byId[parentId];
      if (parent == null || parent.isDeleted) continue;
      final siblings = previousRepoItems
          .where((i) => !i.isDeleted && i.parentRecipeId == parentId)
          .map((i) => byId[i.id]!)
          .toList();
      if (siblings.isEmpty) continue;
      final allChildrenChecked = siblings.every((c) => c.checked);
      if (parent.checked != allChildrenChecked) {
        final updatedParent = parent.copyWith(
          checked: allChildrenChecked,
          checkedAt: allChildrenChecked ? now : null,
          updatedAt: now,
        );
        byId[parentId] = updatedParent;
        changedById[parentId] = updatedParent;
      }
    }

    if (changedById.isEmpty) return;
    final updatedAll = previousRepoItems
        .map((item) => byId[item.id] ?? item)
        .toList();
    final changedItems = changedById.values.toList();

    _emitSortedState(updatedAll);
    await _saveAndEnqueueBatch(
      updatedAll,
      changedItems,
      rollbackItems: previousRepoItems,
    );

    // Learn category, quantity, and unit for newly checked non-recipe items.
    for (final changed in changedItems) {
      if (!changed.isRecipe && changed.checked && changed.name.isNotEmpty) {
        await ShoppingProductsService.instance.learnProductUsage(
          changed.name,
          category: changed.category != GroceryCategory.other
              ? changed.category
              : null,
          quantity: changed.quantity,
          unit: changed.unit,
          weight: 1,
        );
        if (isClosed) return;
      }
    }
  }

  /// Increment quantity with cycling (1 → 2 → 3 → 5 → 10 → 1)
  Future<void> cycleQuantity(String id) async {
    final previousItems = List<GroceryItem>.from(state.items);
    GroceryItem? changedItem;
    final items = state.items.map((item) {
      if (item.id == id) {
        final nextQty = _nextQuantity(item.quantity);
        changedItem = item.copyWith(
          quantity: nextQty,
          updatedAt: DateTime.now(),
        );
        return changedItem!;
      }
      return item;
    }).toList();

    if (changedItem != null) {
      _emitSortedState(items, preserveRecentlyDeleted: true);
      await _persist(changedItem!, rollbackItems: previousItems);
    }
  }

  /// Update full item details (name, note, quantity, unit, and category).
  Future<void> updateItemDetails(
    String id, {
    required String name,
    String? note,
    required double quantity,
    String? unit,
    required GroceryCategory category,
  }) async {
    final normalizedName = _normalizeItemName(name);
    if (normalizedName.isEmpty) return;

    final trimmedNote = note?.trim();
    final finalNote = (trimmedNote == null || trimmedNote.isEmpty)
        ? null
        : trimmedNote;
    final trimmedUnit = unit?.trim();
    final finalUnit = (trimmedUnit == null || trimmedUnit.isEmpty)
        ? null
        : trimmedUnit;
    final clampedQty = _sanitizeQuantity(quantity);

    final previousItems = List<GroceryItem>.from(state.items);
    GroceryItem? changedItem;
    final items = state.items.map((item) {
      if (item.id == id) {
        changedItem = item.copyWith(
          name: normalizedName,
          note: finalNote,
          quantity: clampedQty,
          unit: finalUnit,
          category: category,
          updatedAt: DateTime.now(),
        );
        return changedItem!;
      }
      return item;
    }).toList();

    if (changedItem != null) {
      _emitSortedState(items, preserveRecentlyDeleted: true);
      await _persist(changedItem!, rollbackItems: previousItems);
      if (category != GroceryCategory.other ||
          clampedQty != 1.0 ||
          finalUnit != null) {
        await ShoppingProductsService.instance.learnProductUsage(
          normalizedName,
          category: category != GroceryCategory.other ? category : null,
          quantity: clampedQty,
          unit: finalUnit,
          weight: 2,
        );
        if (isClosed) return;
      }
    }
  }

  /// Uncheck all completed items. Returns the affected item IDs for undo.
  Future<List<String>> uncheckAllCompleted() async {
    final checkedIds = state.items
        .where((item) => item.checked)
        .map((item) => item.id)
        .toSet();
    if (checkedIds.isEmpty) return const [];

    final now = DateTime.now();
    final previousItems = List<GroceryItem>.from(_repository.loadItems());
    final changedItems = <GroceryItem>[];
    final updatedItems = previousItems.map((item) {
      if (!checkedIds.contains(item.id) || item.isDeleted) return item;
      final unchecked = item.copyWith(
        checked: false,
        checkedAt: null,
        updatedAt: now,
      );
      changedItems.add(unchecked);
      return unchecked;
    }).toList();

    _emitSortedState(updatedItems);
    await _saveAndEnqueueBatch(
      updatedItems,
      changedItems,
      rollbackItems: previousItems,
    );
    return changedItems.map((i) => i.id).toList();
  }

  /// Re-check items by ID (used to undo [uncheckAllCompleted]).
  Future<void> recheckItems(List<String> ids) async {
    if (ids.isEmpty) return;
    final idSet = ids.toSet();
    final now = DateTime.now();
    final previousItems = List<GroceryItem>.from(_repository.loadItems());
    final changedItems = <GroceryItem>[];
    final updatedItems = previousItems.map((item) {
      if (!idSet.contains(item.id) || item.isDeleted || item.checked) {
        return item;
      }
      final rechecked = item.copyWith(
        checked: true,
        checkedAt: now,
        updatedAt: now,
      );
      changedItems.add(rechecked);
      return rechecked;
    }).toList();

    if (changedItems.isEmpty) return;

    _emitSortedState(updatedItems);
    await _saveAndEnqueueBatch(
      updatedItems,
      changedItems,
      rollbackItems: previousItems,
    );
  }

  /// Update quantity to an arbitrary value (clamped to a valid positive range)
  Future<void> updateQuantityAndUnit(
    String id,
    double quantity,
    String? unit,
  ) async {
    final clampedQty = _sanitizeQuantity(quantity);
    final previousItems = List<GroceryItem>.from(state.items);
    GroceryItem? changedItem;
    final items = state.items.map((item) {
      if (item.id == id) {
        changedItem = item.copyWith(
          quantity: clampedQty,
          unit: unit,
          updatedAt: DateTime.now(),
        );
        return changedItem!;
      }
      return item;
    }).toList();

    if (changedItem != null) {
      _emitSortedState(items, preserveRecentlyDeleted: true);
      await _persist(changedItem!, rollbackItems: previousItems);
      await ShoppingProductsService.instance.learnProductUsage(
        changedItem!.name,
        quantity: clampedQty,
        unit: unit,
        weight: 2,
      );
      if (isClosed) return;
    }
  }

  /// Soft-delete an item (and its child ingredients if it is a recipe parent).
  /// It stays in "Recently Deleted" for [deletedRetention] before being purged.
  /// Returns the deleted item (so the UI can offer undo) or null if not found.
  ///
  /// [deletedAt] can be passed to keep an item's original deletion time (used
  /// when undoing a restore from "Recently Deleted").
  Future<GroceryItem?> deleteItem(String id, {DateTime? deletedAt}) async {
    final deleted = await deleteRecipeWithChildren(id, deletedAt: deletedAt);
    return deleted.isEmpty ? null : deleted.first;
  }

  /// Soft-delete an item and, if it is a recipe parent, all of its active
  /// child ingredients. Returns all soft-deleted items (parent first) for Undo.
  Future<List<GroceryItem>> deleteRecipeWithChildren(
    String id, {
    DateTime? deletedAt,
  }) async {
    final now = DateTime.now();
    final effectiveDeletedAt = deletedAt ?? now;
    final deletedItems = <GroceryItem>[];

    final previousItems = List<GroceryItem>.from(_repository.loadItems());
    final targetExists = previousItems.any(
      (item) => item.id == id && !item.isDeleted,
    );
    if (!targetExists) return const [];

    final target = previousItems.firstWhere((item) => item.id == id);
    final updatedItems = previousItems.map((item) {
      final shouldDelete =
          !item.isDeleted &&
          (item.id == id || (target.isRecipe && item.parentRecipeId == id));
      if (shouldDelete) {
        final tombstone = item.copyWith(
          isDeleted: true,
          deletedAt: effectiveDeletedAt,
          updatedAt: now,
        );
        deletedItems.add(tombstone);
        return tombstone;
      }
      return item;
    }).toList();

    if (deletedItems.isEmpty) return const [];

    // Emit synchronously first: a dismissed Dismissible must leave the tree
    // before the next frame.
    _emitSortedState(updatedItems);
    final saved = await _saveAndEnqueueBatch(
      updatedItems,
      deletedItems,
      rollbackItems: previousItems,
    );
    return saved ? deletedItems : const [];
  }

  /// Soft-delete multiple items in a single local save and remote WriteBatch,
  /// preserving each item's original [deletedAtById] timestamp (used for undo).
  Future<void> deleteItems(Map<String, DateTime> deletedAtById) async {
    if (deletedAtById.isEmpty) return;
    final now = DateTime.now();
    final previousItems = List<GroceryItem>.from(_repository.loadItems());
    final changed = <GroceryItem>[];
    final updatedItems = previousItems.map((item) {
      final deletedAt = deletedAtById[item.id];
      if (deletedAt == null || item.isDeleted) return item;
      final tombstone = item.copyWith(
        isDeleted: true,
        deletedAt: deletedAt,
        updatedAt: now,
      );
      changed.add(tombstone);
      return tombstone;
    }).toList();

    if (changed.isEmpty) return;
    _emitSortedState(updatedItems);
    await _saveAndEnqueueBatch(
      updatedItems,
      changed,
      rollbackItems: previousItems,
    );
  }

  /// Restore soft-deleted items. When [uncheck] is true the restored items are
  /// also unchecked (used when restoring from "Recently Deleted").
  Future<void> restoreItems(List<String> ids, {bool uncheck = false}) async {
    if (ids.isEmpty) return;
    final idSet = ids.toSet();
    final now = DateTime.now();
    final previousItems = List<GroceryItem>.from(_repository.loadItems());
    final changed = <GroceryItem>[];
    final items = previousItems.map((item) {
      if (!idSet.contains(item.id) || !item.isDeleted) return item;
      final restored = item.copyWith(
        isDeleted: false,
        deletedAt: null,
        updatedAt: now,
        checked: uncheck ? false : null,
        checkedAt: uncheck ? null : item.checkedAt,
      );
      changed.add(restored);
      return restored;
    }).toList();

    if (changed.isEmpty) return;

    _emitSortedState(items);
    final saved = await _saveAndEnqueueBatch(
      items,
      changed,
      rollbackItems: previousItems,
    );
    if (!saved) return;
    for (final item in changed) {
      _purgeEnqueuedIds.remove(item.id);
    }
  }

  /// Permanently delete items locally and remotely (no undo).
  Future<void> permanentlyDelete(List<String> ids) async {
    if (ids.isEmpty) return;
    final idSet = ids.toSet();
    final previousItems = List<GroceryItem>.from(_repository.loadItems());
    // Emit synchronously first (Dismissible in "Recently Deleted").
    _emitSortedState(
      previousItems.where((i) => !idSet.contains(i.id)).toList(),
    );
    try {
      for (final id in idSet) {
        await _repository.deleteItem(id);
        _purgeEnqueuedIds.add(id);
      }
      _enqueueDeleteBatch(idSet.toList());
    } catch (e) {
      if (!isClosed) {
        _emitSortedState(previousItems);
        _emitState(state.copyWith(error: 'Failed to delete items: $e'));
      }
    }
  }

  /// Permanently delete all tombstones older than [deletedRetention].
  Future<void> purgeExpiredDeletedItems() async {
    if (isClosed) return;
    final items = _repository.loadItems();
    final expired = items.where(isExpiredTombstone).map((i) => i.id).toList();
    if (expired.isEmpty) return;
    for (final id in expired) {
      await _repository.deleteItem(id);
    }
    _enqueueRemotePurgeBatch(expired);
    if (isClosed) return;
    _emitSortedState(_repository.loadItems());
  }

  /// Reorder items (for drag-and-drop)
  Future<void> reorderItem(int oldIndex, int newIndex) async {
    final items = List<GroceryItem>.from(state.items);
    if (oldIndex < newIndex) {
      newIndex -= 1;
    }
    final item = items.removeAt(oldIndex);
    items.insert(newIndex, item);

    // Save the new order in meta if supported, or just rely on local state for now.
    // Ideally we persist an 'order' field or update a meta document.
    // For now, we update the state.
    // If we want to persist sort order, we need to update the repository's order meta.

    // We'll trust the repository to handle order saving if we save all items?
    // Or we explicitly save order.
    // GroceryRepository has updateOrder.
    unawaited(_repository.updateOrder(items.map((e) => e.id).toList()));

    emit(state.copyWith(items: items));
  }

  /// Update item name
  Future<void> updateItemName(String id, String newName) async {
    final normalizedName = _normalizeItemName(newName);
    if (normalizedName.isEmpty) return;

    final previousItems = List<GroceryItem>.from(state.items);
    GroceryItem? changedItem;
    final items = state.items.map((item) {
      if (item.id == id) {
        changedItem = item.copyWith(
          name: normalizedName,
          updatedAt: DateTime.now(),
        );
        return changedItem!;
      }
      return item;
    }).toList();

    if (changedItem != null) {
      _emitSortedState(items, preserveRecentlyDeleted: true);
      await _persist(changedItem!, rollbackItems: previousItems);
    }
  }

  /// Update category
  Future<void> updateCategory(String id, GroceryCategory category) async {
    final previousItems = List<GroceryItem>.from(state.items);
    GroceryItem? changedItem;
    final items = state.items.map((item) {
      if (item.id == id) {
        // Learn this new mapping with higher weight
        ShoppingProductsService.instance.learnProductUsage(
          item.name,
          category: category,
          weight: 2,
        );

        changedItem = item.copyWith(
          category: category,
          updatedAt: DateTime.now(),
        );
        return changedItem!;
      }
      return item;
    }).toList();

    if (changedItem != null) {
      _emitSortedState(items, preserveRecentlyDeleted: true);
      await _persist(changedItem!, rollbackItems: previousItems);
    }
  }

  /// Toggle aisle mode
  void toggleAisleMode() {
    _hasToggledAisleMode = true;
    final nextValue = !state.aisleModeEnabled;
    emit(state.copyWith(aisleModeEnabled: nextValue));
    unawaited(_saveBoolPreference(_aisleModeKey, nextValue));
  }

  /// Toggle flat view mode
  void toggleFlatView() {
    _hasToggledFlatView = true;
    final nextValue = !state.flatViewEnabled;
    emit(state.copyWith(flatViewEnabled: nextValue));
    unawaited(_saveBoolPreference(_flatViewKey, nextValue));
  }

  /// Clear all checked items (soft-delete). Returns the ids that were cleared
  /// so the UI can offer undo.
  Future<List<String>> clearCheckedItems() async {
    final checkedIds = state.items
        .where((item) => item.checked)
        .map((item) => item.id)
        .toSet();
    if (checkedIds.isEmpty) return const [];

    final now = DateTime.now();
    final previousItems = List<GroceryItem>.from(_repository.loadItems());
    final changedItems = <GroceryItem>[];
    final updatedItems = previousItems.map((item) {
      if (!checkedIds.contains(item.id) || item.isDeleted) return item;
      final deletedItem = item.copyWith(
        isDeleted: true,
        deletedAt: now,
        updatedAt: now,
      );
      changedItems.add(deletedItem);
      return deletedItem;
    }).toList();

    _emitSortedState(updatedItems);
    await _saveAndEnqueueBatch(
      updatedItems,
      changedItems,
      rollbackItems: previousItems,
    );
    return changedItems.map((i) => i.id).toList();
  }

  /// Helper: Calculate next quantity in cycle
  static double _nextQuantity(double current) {
    const cycle = [1.0, 2.0, 3.0, 5.0, 10.0];
    final idx = cycle.indexOf(current);
    if (idx == -1) return 1.0;
    return cycle[(idx + 1) % cycle.length];
  }

  void _emitState(ShoppingState next) => emit(next);

  void updateDraftText(String text) {
    if (state.manualCategoryOverride) {
      if (text.trim() != state.manualOverrideText) {
        emit(state.copyWith(manualCategoryOverride: false));
      } else {
        return;
      }
    }

    if (text.trim().isEmpty) {
      if (state.selectedCategory != GroceryCategory.other ||
          state.suggestedText != null) {
        emit(
          state.copyWith(
            selectedCategory: GroceryCategory.other,
            suggestedText: null,
            suggestionConfidence: 0.0,
          ),
        );
      }
      return;
    }

    final suggestion = ShoppingProductsService.instance.getProductSuggestion(
      text.trim(),
    );
    final nextSuggestedText = suggestion?.product;
    final nextSuggestionConfidence = suggestion?.confidence ?? 0.0;

    final learned = ShoppingProductsService.instance.getCategoryForProduct(
      text.trim(),
    );
    final nextCategory = learned ?? GroceryCategory.other;

    if (nextCategory != state.selectedCategory ||
        nextSuggestedText != state.suggestedText ||
        nextSuggestionConfidence != state.suggestionConfidence) {
      emit(
        state.copyWith(
          selectedCategory: nextCategory,
          suggestedText: nextSuggestedText,
          suggestionConfidence: nextSuggestionConfidence,
        ),
      );
    }
  }

  void setManualCategory(GroceryCategory category, String text) {
    emit(
      state.copyWith(
        selectedCategory: category,
        manualCategoryOverride: true,
        manualOverrideText: text.trim(),
      ),
    );
  }
}
