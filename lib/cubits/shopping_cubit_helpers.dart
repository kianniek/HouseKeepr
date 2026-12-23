part of 'shopping_cubit.dart';

extension _ShoppingCubitHelpers on ShoppingCubit {
  Future<bool> _persist(
    GroceryItem item, {
    List<GroceryItem>? rollbackItems,
  }) async {
    try {
      await _repository.saveItem(item);
      _writeQueue?.enqueueOp(
        QueueOp(
          type: QueueOpType.saveGrocery,
          id: item.id,
          payload: item.toMap(),
        ),
      );
      return true;
    } catch (e) {
      if (!isClosed) {
        if (rollbackItems != null) {
          _emitSortedState(rollbackItems, preserveRecentlyDeleted: true);
        }
        _emitState(state.copyWith(error: 'Failed to save item: $e'));
      }
      return false;
    }
  }

  Future<bool> _saveAndEnqueueBatch(
    List<GroceryItem> allItemsToSave,
    List<GroceryItem> changedItems, {
    List<GroceryItem>? rollbackItems,
  }) async {
    try {
      await _repository.saveItems(allItemsToSave);
      _enqueueSaveBatch(changedItems);
      return true;
    } catch (e) {
      if (!isClosed) {
        if (rollbackItems != null) {
          _emitSortedState(rollbackItems);
        }
        _emitState(state.copyWith(error: 'Failed to save changes: $e'));
      }
      return false;
    }
  }

  bool _unitsMatchForMerge(String? a, String? b) {
    final normA = a?.trim().toLowerCase() ?? '';
    final normB = b?.trim().toLowerCase() ?? '';
    return normA == normB;
  }

  double _sanitizeQuantity(double quantity) {
    if (!quantity.isFinite) return 1.0;
    return quantity.clamp(0.1, double.maxFinite).toDouble();
  }

  /// Returns true if [remote] should overwrite [local].
  /// Prefers `serverVersion` when both items carry it; otherwise falls back
  /// to UTC `updatedAt` comparison.
  bool _isRemoteNewer(GroceryItem remote, GroceryItem local) {
    final remoteVersion = remote.serverVersion;
    final localVersion = local.serverVersion;
    if (remoteVersion != null && localVersion != null) {
      if (remoteVersion != localVersion) {
        return remoteVersion > localVersion;
      }
    }
    return remote.updatedAt.toUtc().isAfter(local.updatedAt.toUtc());
  }

  void _enqueueSaveBatch(List<GroceryItem> items) {
    if (items.isEmpty || _writeQueue == null) return;
    if (items.length == 1) {
      final item = items.first;
      _writeQueue!.enqueueOp(
        QueueOp(
          type: QueueOpType.saveGrocery,
          id: item.id,
          payload: item.toMap(),
        ),
      );
      return;
    }
    _writeQueue!.enqueueOp(
      QueueOp(
        type: QueueOpType.saveGroceryItemsBatch,
        id: 'batch_save_${DateTime.now().millisecondsSinceEpoch}',
        payload: <String, dynamic>{
          'items': items.map((i) => i.toMap()).toList(),
        },
      ),
    );
  }

  void _enqueueDeleteBatch(List<String> ids) {
    if (ids.isEmpty || _writeQueue == null) return;
    if (ids.length == 1) {
      _writeQueue!.enqueueOp(
        QueueOp(type: QueueOpType.deleteGrocery, id: ids.first),
      );
      return;
    }
    _writeQueue!.enqueueOp(
      QueueOp(
        type: QueueOpType.deleteGroceryItemsBatch,
        id: 'batch_del_${DateTime.now().millisecondsSinceEpoch}',
        payload: <String, dynamic>{'ids': ids},
      ),
    );
  }

  /// Enqueue a remote hard-delete once per session for [ids].
  void _enqueueRemotePurgeBatch(List<String> ids) {
    if (ids.isEmpty) return;
    if (_writeQueue == null) {
      _pendingRemotePurgeIds.addAll(ids);
      return; // retried once the queue is attached
    }
    final toPurge = ids.where(_purgeEnqueuedIds.add).toList();
    _enqueueDeleteBatch(toPurge);
  }

  String _normalizeItemName(String input) {
    final collapsed = input.trim().replaceAll(RegExp(r'\s+'), ' ');
    if (collapsed.isEmpty) return '';
    return collapsed
        .split(' ')
        .where((word) => word.isNotEmpty)
        .map(
          (word) => word.length == 1
              ? word.toUpperCase()
              : '${word[0].toUpperCase()}${word.substring(1)}',
        )
        .join(' ');
  }

  /// Helper: Sort items with bottom-sorting (unchecked first, then checked)
  void _emitSortedState(
    List<GroceryItem> items, {
    bool preserveRecentlyDeleted = false,
    GroceryCategory? selectedCategory,
    bool? manualCategoryOverride,
    String? manualOverrideText,
    String? suggestedText,
    double? suggestionConfidence,
  }) {
    final visibleItems = items.where((i) => !i.isDeleted).toList();
    final unchecked = visibleItems.where((i) => !i.checked).toList();
    final checked = visibleItems.where((i) => i.checked).toList();

    // Sort unchecked by category, then by creation time
    unchecked.sort((a, b) {
      final catCmp = a.category.displayName.compareTo(b.category.displayName);
      if (catCmp != 0) return catCmp;
      return a.createdAt.compareTo(b.createdAt);
    });

    // Capture once so the comparator is stable/transitive.
    final now = DateTime.now();

    // Sort checked by checked time (most recent first)
    checked.sort((a, b) => (b.checkedAt ?? now).compareTo(a.checkedAt ?? now));

    final sorted = [...unchecked, ...checked];

    final recentlyDeleted = preserveRecentlyDeleted
        ? state.recentlyDeleted
        : (items
              .where(
                (i) =>
                    i.isDeleted &&
                    !ShoppingCubit.isExpiredTombstone(i, now: now),
              )
              .toList()
            ..sort(
              (a, b) => ShoppingCubit.deletedMoment(
                b,
              ).compareTo(ShoppingCubit.deletedMoment(a)),
            ));

    _emitState(
      state.copyWith(
        items: sorted,
        recentlyDeleted: recentlyDeleted,
        selectedCategory: selectedCategory ?? state.selectedCategory,
        manualCategoryOverride:
            manualCategoryOverride ?? state.manualCategoryOverride,
        manualOverrideText: manualOverrideText ?? state.manualOverrideText,
        suggestedText: suggestedText ?? state.suggestedText,
        suggestionConfidence:
            suggestionConfidence ?? state.suggestionConfidence,
      ),
    );
  }
}
