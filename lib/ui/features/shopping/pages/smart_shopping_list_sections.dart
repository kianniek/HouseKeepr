part of 'smart_shopping_list_page.dart';

extension _SmartShoppingListSections on _SmartShoppingListPageState {
  Widget _buildQuickAddSection(BuildContext context, bool isMobile) {
    return BlocConsumer<ShoppingCubit, ShoppingState>(
      listenWhen: (prev, curr) => prev.suggestedText != curr.suggestedText,
      listener: (context, state) {
        _syncGhostController(state.suggestedText);
      },
      buildWhen: (prev, curr) =>
          prev.selectedCategory != curr.selectedCategory ||
          prev.suggestedText != curr.suggestedText ||
          prev.suggestionConfidence != curr.suggestionConfidence ||
          prev.manualCategoryOverride != curr.manualCategoryOverride,
      builder: (context, state) {
        final l10n = AppLocalizations.of(context);
        const inputPadding = EdgeInsets.symmetric(horizontal: 16, vertical: 12);
        final inputTextStyle = Theme.of(context).textTheme.bodyLarge;

        final currentText = _itemController.text;
        final suggestedText = state.suggestedText;
        final suggestionLower = suggestedText?.toLowerCase();
        final currentLower = currentText.toLowerCase();

        final showGhost =
            suggestedText != null &&
            currentLower.isNotEmpty &&
            suggestionLower != null &&
            suggestionLower.startsWith(currentLower);

        return Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Stack(
                children: [
                  if (showGhost)
                    ExcludeFocus(
                      child: ExcludeSemantics(
                        child: IgnorePointer(
                          child: TextField(
                            controller: _ghostController,
                            enabled: false,
                            readOnly: true,
                            style: inputTextStyle?.copyWith(
                              color: Theme.of(
                                context,
                              ).hintColor.withValues(alpha: 0.5),
                            ),
                            decoration: InputDecoration(
                              // Match the decoration EXACTLY
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: Colors.transparent,
                                ),
                              ),
                              enabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: Colors.transparent,
                                ),
                              ),
                              disabledBorder: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                                borderSide: const BorderSide(
                                  color: Colors.transparent,
                                ),
                              ),
                              contentPadding: inputPadding,
                            ),
                          ),
                        ),
                      ),
                    ),

                  // ACTUAL INPUT LAYER
                  Focus(
                    onFocusChange: (hasFocus) {
                      if (_showCategoryChips != hasFocus) {
                        _setShowCategoryChips(hasFocus);
                      }
                    },
                    child: Row(
                      children: [
                        Expanded(
                          child: TextField(
                            controller: _itemController,
                            focusNode: _itemFocusNode,
                            style: inputTextStyle,
                            decoration: InputDecoration(
                              hintText: l10n.addItem,
                              suffixText: showGhost
                                  ? null
                                  : l10n.inCategory(
                                      state.selectedCategory.displayName,
                                    ),
                              suffixStyle: Theme.of(
                                context,
                              ).textTheme.labelSmall,
                              border: OutlineInputBorder(
                                borderRadius: BorderRadius.circular(12),
                              ),
                              contentPadding: inputPadding,
                              // Important: Make background transparent so ghost shows through
                              filled: false,
                            ),
                            onSubmitted: (_) => _addItem(),
                            textInputAction: TextInputAction.done,
                          ),
                        ),
                        const SizedBox(width: 8),
                        IconButton.filledTonal(
                          onPressed: () => _importRecipe(context),
                          icon: const Icon(Icons.restaurant_menu),
                          tooltip: l10n.importRecipe,
                        ),
                        const SizedBox(width: 6),
                        IconButton.filledTonal(
                          onPressed: () async {
                            final parsedItems = await showBulkImportDialog(
                              context,
                            );
                            if (parsedItems != null &&
                                parsedItems.isNotEmpty &&
                                context.mounted) {
                              final confirmedItems =
                                  await showBulkImportConfirmationDialog(
                                    context,
                                    parsedItems,
                                  );
                              if (confirmedItems != null && context.mounted) {
                                await context.read<ShoppingCubit>().addItems(
                                  confirmedItems,
                                );
                                AppHaptics.instance.confirm();
                              }
                            }
                          },
                          icon: const Icon(Icons.playlist_add),
                          tooltip: l10n.bulkAdd,
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              // Category chips - selected first with animation
              AnimatedSwitcher(
                duration: const Duration(milliseconds: 200),
                switchInCurve: Curves.easeOut,
                switchOutCurve: Curves.easeIn,
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: SizeTransition(sizeFactor: animation, child: child),
                ),
                child: _showCategoryChips
                    ? _buildCategoryHexGrid(context, state)
                    : const SizedBox.shrink(),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildCategoryHexGrid(BuildContext context, ShoppingState state) {
    const chipSize = 48.0;
    const hSpacing = chipSize * 0.1;
    const vSpacing = chipSize * 0.1;

    return LayoutBuilder(
      builder: (context, constraints) {
        final maxWidth = constraints.maxWidth;
        final baseColumns = ((maxWidth + hSpacing) / (chipSize + hSpacing))
            .floor()
            .clamp(1, GroceryCategory.values.length);

        final rows = <Widget>[];
        var index = 0;
        var rowIndex = 0;

        while (index < GroceryCategory.values.length) {
          final isOffsetRow = rowIndex.isOdd && baseColumns > 1;
          final columns = isOffsetRow ? baseColumns - 1 : baseColumns;
          final rowItems = <Widget>[];

          for (
            var col = 0;
            col < columns && index < GroceryCategory.values.length;
            col++
          ) {
            final cat = GroceryCategory.values[index];
            rowItems.add(_buildCategoryChip(context, cat, chipSize, state));

            if (col < columns - 1) {
              rowItems.add(const SizedBox(width: hSpacing));
            }
            index++;
          }

          rows.add(
            Row(
              // This is the magic line that centers the chips horizontally
              mainAxisAlignment: MainAxisAlignment.center,
              children: rowItems,
            ),
          );

          if (index < GroceryCategory.values.length) {
            rows.add(const SizedBox(height: vSpacing));
          }
          rowIndex++;
        }

        return Column(
          // Centers the entire block of rows if the container is wider than the grid
          crossAxisAlignment: CrossAxisAlignment.center,
          children: rows,
        );
      },
    );
  }

  Widget _buildCategoryChip(
    BuildContext context,
    GroceryCategory cat,
    double size,
    ShoppingState state,
  ) {
    return SizedBox(
      width: size,
      height: size,
      child: TweenAnimationBuilder<double>(
        tween: Tween(
          begin: 1.0,
          end: state.selectedCategory == cat ? 1.05 : 1.0,
        ),
        duration: const Duration(milliseconds: 200),
        builder: (context, scale, child) =>
            Transform.scale(scale: scale, child: child),
        child: Tooltip(
          message: cat.displayName,
          triggerMode: TooltipTriggerMode.tap,
          child: FilterChip(
            label: Text(cat.emoji),
            selected: state.selectedCategory == cat,
            showCheckmark: false,
            materialTapTargetSize: MaterialTapTargetSize.padded,
            padding: const EdgeInsets.all(0),
            shape: const CircleBorder(),
            onSelected: (_) {
              context.read<ShoppingCubit>().setManualCategory(
                cat,
                _itemController.text.trim(),
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildTileForItem(
    BuildContext context,
    GroceryItem item,
    Map<String, List<GroceryItem>> childrenByRecipeId,
    bool aisleMode, {
    bool initiallyExpanded = true,
  }) {
    if (item.isRecipe) {
      return RecipeShoppingListTile(
        key: ValueKey(item.id),
        recipe: item,
        ingredients: childrenByRecipeId[item.id] ?? const [],
        aisleMode: aisleMode,
        initiallyExpanded: initiallyExpanded,
        onToggleRecipe: () => context.read<ShoppingCubit>().toggleItem(item.id),
        onDeleteRecipe: () => _deleteRecipeWithUndo(context, item),
        onToggleIngredient: (ing) =>
            context.read<ShoppingCubit>().toggleItem(ing.id),
        onDeleteIngredient: (ing) => _deleteWithUndo(context, ing.id),
        onIngredientQuantity: (ing) =>
            context.read<ShoppingCubit>().cycleQuantity(ing.id),
        onIngredientQuantityLongPress: (ing) async {
          final newQtyUnit = await showQuantityPickerDialog(
            context,
            currentQuantity: ing.quantity,
            currentUnit: ing.unit,
          );
          if (newQtyUnit != null && context.mounted) {
            unawaited(
              context.read<ShoppingCubit>().updateQuantityAndUnit(
                ing.id,
                newQtyUnit.$1,
                newQtyUnit.$2,
              ),
            );
          }
        },
        onIngredientLongPress: (ing) => _editItem(context, ing),
      );
    }

    return ShoppingListItemTile(
      item: item,
      aisleMode: aisleMode,
      onCheck: () => context.read<ShoppingCubit>().toggleItem(item.id),
      onDelete: () => _deleteWithUndo(context, item.id),
      onQuantity: () => context.read<ShoppingCubit>().cycleQuantity(item.id),
      onQuantityLongPress: () async {
        final newQtyUnit = await showQuantityPickerDialog(
          context,
          currentQuantity: item.quantity,
          currentUnit: item.unit,
        );
        if (newQtyUnit != null && context.mounted) {
          unawaited(
            context.read<ShoppingCubit>().updateQuantityAndUnit(
              item.id,
              newQtyUnit.$1,
              newQtyUnit.$2,
            ),
          );
        }
      },
      onLongPress: () => _editItem(context, item),
    );
  }

  double _sectionHeaderHeight(BuildContext context) {
    final scaler = MediaQuery.textScalerOf(context);
    final titleSize = Theme.of(context).textTheme.titleMedium?.fontSize ?? 16.0;
    final scaled = scaler.scale(titleSize) * 1.4 + 20.0;
    return scaled < 48.0 ? 48.0 : scaled;
  }

  Widget _buildRecipesSection(
    BuildContext context,
    List<GroceryItem> recipes,
    Map<String, List<GroceryItem>> childrenByRecipeId,
    bool aisleMode,
  ) {
    final l10n = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final headerHeight = _sectionHeaderHeight(context);
    return SliverMainAxisGroup(
      slivers: [
        SliverPersistentHeader(
          pinned: true,
          delegate: _SectionHeaderDelegate(
            height: headerHeight,
            rebuildKey: (
              'recipes',
              l10n.recipesSectionTitle,
              recipes.length,
              theme.scaffoldBackgroundColor,
              theme.colorScheme.primary,
            ),
            child: Container(
              color: theme.scaffoldBackgroundColor,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Text(
                    '🍳',
                    style: theme.textTheme.titleLarge?.copyWith(fontSize: 24),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      l10n.recipesSectionTitle,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      recipes.length.toString(),
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        SliverList(
          delegate: SliverChildBuilderDelegate((context, index) {
            return _buildTileForItem(
              context,
              recipes[index],
              childrenByRecipeId,
              aisleMode,
            );
          }, childCount: recipes.length),
        ),
      ],
    );
  }

  Widget _buildCategorySection(
    BuildContext context,
    GroceryCategory category,
    List<GroceryItem> items,
    bool aisleMode,
  ) {
    final theme = Theme.of(context);
    final headerHeight = _sectionHeaderHeight(context);
    return SliverMainAxisGroup(
      slivers: [
        // Sticky header
        SliverPersistentHeader(
          pinned: true,
          delegate: _SectionHeaderDelegate(
            height: headerHeight,
            rebuildKey: (
              category,
              items.length,
              theme.scaffoldBackgroundColor,
              theme.colorScheme.primary,
            ),
            child: Container(
              color: theme.scaffoldBackgroundColor,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              child: Row(
                children: [
                  Text(
                    category.emoji,
                    style: theme.textTheme.titleLarge?.copyWith(fontSize: 24),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      category.displayName,
                      style: theme.textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: theme.colorScheme.primary.withValues(alpha: 0.2),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Text(
                      items.length.toString(),
                      style: theme.textTheme.labelSmall,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        // Items in category
        SliverList(
          delegate: SliverChildBuilderDelegate((context, index) {
            final item = items[index];
            return ShoppingListItemTile(
              item: item,
              aisleMode: aisleMode,
              onCheck: () => context.read<ShoppingCubit>().toggleItem(item.id),
              onDelete: () => _deleteWithUndo(context, item.id),
              onQuantity: () =>
                  context.read<ShoppingCubit>().cycleQuantity(item.id),
              onQuantityLongPress: () async {
                final newQtyUnit = await showQuantityPickerDialog(
                  context,
                  currentQuantity: item.quantity,
                  currentUnit: item.unit,
                );
                if (newQtyUnit != null && context.mounted) {
                  unawaited(
                    context.read<ShoppingCubit>().updateQuantityAndUnit(
                      item.id,
                      newQtyUnit.$1,
                      newQtyUnit.$2,
                    ),
                  );
                }
              },
              onLongPress: () => _editItem(context, item),
            );
          }, childCount: items.length),
        ),
      ],
    );
  }

  Widget _buildCompletedHeader(int count) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    return Material(
      color: scheme.surface,
      child: InkWell(
        onTap: _toggleCompletedExpanded,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
          child: Row(
            children: [
              Icon(Icons.check_circle, color: scheme.primary),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  l10n.completedCount(count),
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.bold,
                    color: scheme.primary,
                  ),
                ),
              ),
              Icon(
                _completedExpanded ? Icons.expand_less : Icons.expand_more,
                color: scheme.onSurfaceVariant,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SectionHeaderDelegate extends SliverPersistentHeaderDelegate {
  final double height;
  final Object rebuildKey;
  final Widget child;

  _SectionHeaderDelegate({
    required this.height,
    required this.rebuildKey,
    required this.child,
  });

  @override
  Widget build(
    BuildContext context,
    double shrinkOffset,
    bool overlapsContent,
  ) {
    return SizedBox.expand(child: child);
  }

  @override
  double get maxExtent => height;

  @override
  double get minExtent => height;

  @override
  bool shouldRebuild(covariant _SectionHeaderDelegate oldDelegate) {
    return oldDelegate.height != height || oldDelegate.rebuildKey != rebuildKey;
  }
}
