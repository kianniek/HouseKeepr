part of 'smart_shopping_list_page.dart';

extension _SmartShoppingListActions on _SmartShoppingListPageState {
  Future<void> _importRecipe(BuildContext context, {String? initialUrl}) async {
    final cubit = context.read<ShoppingCubit>();
    final result = await showRecipeImportDialog(
      context,
      initialUrl: initialUrl,
    );
    if (result == null || !mounted) return;

    await cubit.addRecipe(
      title: result.title,
      url: result.url,
      sourceName: result.sourceName,
      servings: result.servings,
      imageUrl: result.imageUrl,
      ingredients: result.ingredients,
    );
    AppHaptics.instance.confirm();

    if (initialUrl != null) {
      _itemController.clear();
    }
  }

  Future<void> _editItem(BuildContext context, GroceryItem item) async {
    final cubit = context.read<ShoppingCubit>();
    final result = await showShoppingEditItemDialog(context, item: item);
    if (result == null || !mounted) return;
    await cubit.updateItemDetails(
      item.id,
      name: result.name,
      note: result.note,
      quantity: result.quantity,
      unit: result.unit,
      category: result.category,
    );
  }

  Future<void> _uncheckAllWithUndo(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final cubit = context.read<ShoppingCubit>();
    final ids = await cubit.uncheckAllCompleted();
    if (ids.isEmpty || !mounted) return;
    showUndoToast(
      this.context,
      icon: Icons.undo,
      message: ids.length == 1
          ? l10n.oneItemUnchecked
          : l10n.itemsUnchecked(ids.length),
      onUndo: () => cubit.recheckItems(ids),
    );
  }

  void _shareList(BuildContext context, ShoppingState state) {
    final l10n = AppLocalizations.of(context);
    final unchecked = state.items.where((i) => !i.checked).toList();
    if (unchecked.isEmpty) return;

    String formatItemLine(GroceryItem item, {String indent = ''}) {
      final qtyStr = item.quantity % 1 == 0
          ? item.quantity.toInt().toString()
          : item.quantity.toTrimmedFixed(2);
      final unitLabel = formatQuantityUnit(item.unit, item.quantity);
      final qtyPart = unitLabel != null && unitLabel.isNotEmpty
          ? '$qtyStr $unitLabel'
          : (item.quantity == 1.0 ? '' : '${qtyStr}x');
      final prefix = qtyPart.isNotEmpty ? '$indent- $qtyPart ' : '$indent- ';
      final notePart = (item.note != null && item.note!.isNotEmpty)
          ? ' (${item.note})'
          : '';
      return '$prefix${item.name}$notePart';
    }

    final childrenByRecipeId = <String, List<GroceryItem>>{};
    final topLevel = <GroceryItem>[];
    for (final item in unchecked) {
      if (item.parentRecipeId != null) {
        childrenByRecipeId
            .putIfAbsent(item.parentRecipeId!, () => [])
            .add(item);
      } else {
        topLevel.add(item);
      }
    }

    // Keep orphaned unchecked ingredients whose parent recipe is checked or absent
    final parentIds = topLevel
        .where((i) => i.isRecipe)
        .map((i) => i.id)
        .toSet();
    for (final entry in childrenByRecipeId.entries) {
      if (!parentIds.contains(entry.key)) {
        topLevel.addAll(entry.value);
      }
    }

    final buffer = StringBuffer('${l10n.shoppingList}\n');
    if (state.flatViewEnabled) {
      for (final item in topLevel) {
        if (item.isRecipe) {
          buffer.writeln('🍳 ${item.name}');
          final children = childrenByRecipeId[item.id] ?? const [];
          for (final child in children) {
            buffer.writeln(formatItemLine(child, indent: '  '));
          }
        } else {
          buffer.writeln(formatItemLine(item));
        }
      }
    } else {
      final recipes = topLevel.where((i) => i.isRecipe).toList();
      final standalone = topLevel.where((i) => !i.isRecipe).toList();
      if (recipes.isNotEmpty) {
        buffer.writeln('\n🍳 ${l10n.recipesSectionTitle}');
        for (final recipe in recipes) {
          buffer.writeln(recipe.name);
          final children = childrenByRecipeId[recipe.id] ?? const [];
          for (final child in children) {
            buffer.writeln(formatItemLine(child, indent: '  '));
          }
        }
      }
      final grouped = <GroceryCategory, List<GroceryItem>>{};
      for (final item in standalone) {
        grouped.putIfAbsent(item.category, () => []).add(item);
      }
      for (final entry in grouped.entries) {
        buffer.writeln('\n${entry.key.emoji} ${entry.key.displayName}');
        for (final item in entry.value) {
          buffer.writeln(formatItemLine(item));
        }
      }
    }

    SharePlus.instance.share(ShareParams(text: buffer.toString().trim()));
  }

  /// Soft-delete an item and offer an undo toast.
  Future<void> _deleteWithUndo(BuildContext context, String id) async {
    final l10n = AppLocalizations.of(context);
    final cubit = context.read<ShoppingCubit>();
    final deleted = await cubit.deleteItem(id);
    if (deleted == null || !mounted) return;
    showUndoToast(
      this.context,
      icon: Icons.delete_outline,
      message: deleted.name.isEmpty
          ? l10n.itemDeleted
          : l10n.namedItemDeleted(deleted.name),
      onUndo: () {
        AppHaptics.instance.confirm();
        cubit.restoreItems([id]);
      },
    );
  }

  /// Soft-delete a recipe parent container and all of its child ingredients,
  /// offering an undo toast that restores the whole group.
  Future<void> _deleteRecipeWithUndo(
    BuildContext context,
    GroceryItem recipe,
  ) async {
    final l10n = AppLocalizations.of(context);
    final cubit = context.read<ShoppingCubit>();
    final deleted = await cubit.deleteRecipeWithChildren(recipe.id);
    if (deleted.isEmpty || !mounted) return;
    final ids = deleted.map((i) => i.id).toList();
    showUndoToast(
      this.context,
      icon: Icons.delete_outline,
      message: l10n.recipeDeleted(recipe.name),
      onUndo: () => cubit.restoreItems(ids),
    );
  }

  /// Clear all checked items and offer an undo toast.
  Future<void> _clearCheckedWithUndo(BuildContext context) async {
    final l10n = AppLocalizations.of(context);
    final cubit = context.read<ShoppingCubit>();
    final ids = await cubit.clearCheckedItems();
    if (ids.isEmpty || !mounted) return;
    showUndoToast(
      this.context,
      icon: Icons.playlist_remove,
      message: ids.length == 1
          ? l10n.oneItemCleared
          : l10n.itemsCleared(ids.length),
      onUndo: () => cubit.restoreItems(ids),
    );
  }

  Future<void> _openAddProductDialog(BuildContext context) async {
    final prefs = await SharedPreferences.getInstance();
    final service = ShoppingProductsService.instance;
    await service.init(prefs);
    if (!context.mounted) return;
    await showDialog<void>(
      context: context,
      builder: (_) => ShoppingAddProductDialog(productsService: service),
    );
  }

  void _openRecentlyDeleted(BuildContext context) {
    final cubit = context.read<ShoppingCubit>();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BlocProvider.value(
          value: cubit,
          child: const RecentlyDeletedPage(),
        ),
      ),
    );
  }
}
