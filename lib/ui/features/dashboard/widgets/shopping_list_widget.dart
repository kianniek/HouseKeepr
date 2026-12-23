import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../../core/extensions.dart';
import '../../../../../core/quantity_unit_formatter.dart';
import '../../../../../cubits/shopping_cubit.dart';
import '../../../../../generated/app_localizations.dart';
import '../../../../../home_screen.dart';
import '../../../../../models/grocery_item.dart';
import '../../../../../services/app_haptics.dart';
import '../../../common/widgets/undo_toast.dart';
import '../../shopping/pages/smart_shopping_list_page.dart';

class ShoppingListWidget extends StatelessWidget {
  const ShoppingListWidget({super.key});

  void _openShopping(BuildContext context) {
    final homeState = context.findAncestorStateOfType<HomeScreenState>();
    if (homeState != null) {
      homeState.selectTab(HomeTab.shopping);
      return;
    }

    final shoppingCubit = context.read<ShoppingCubit>();
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => BlocProvider.value(
          value: shoppingCubit,
          child: const SmartShoppingListPage(),
        ),
      ),
    );
  }

  Future<void> _toggleItem(BuildContext context, GroceryItem item) async {
    final cubit = context.read<ShoppingCubit>();
    AppHaptics.instance.confirm();
    await cubit.toggleItem(item.id);
    if (!context.mounted) return;
    final l10n = AppLocalizations.of(context);
    showUndoToast(
      context,
      message: l10n.checkedOffItem(item.name),
      icon: Icons.shopping_cart_outlined,
      onUndo: () => cubit.toggleItem(item.id),
    );
  }

  String _formatQuantity(GroceryItem item) {
    final qty = item.quantity;
    final qtyStr = qty == qty.roundToDouble()
        ? qty.toInt().toString()
        : qty.toTrimmedFixed(1);
    final unit = formatQuantityUnit(item.unit, qty);
    if (unit != null && unit.isNotEmpty) {
      return '$qtyStr $unit';
    }
    if (qty != 1.0) {
      return '×$qtyStr';
    }
    return '';
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final textTheme = Theme.of(context).textTheme;

    return BlocBuilder<ShoppingCubit, ShoppingState>(
      buildWhen: (previous, current) => previous.items != current.items,
      builder: (context, state) {
        final activeUnchecked = state.items
            .where((item) => !item.isDeleted && !item.checked)
            .toList();
        final unbought = activeUnchecked
            .where((item) => !item.isRecipe)
            .toList();
        final uncheckedRecipes = activeUnchecked
            .where((item) => item.isRecipe)
            .toList();
        final displayItems = unbought.isNotEmpty ? unbought : uncheckedRecipes;
        final previewItems = displayItems.take(3).toList();
        final remainingCount = displayItems.length - previewItems.length;

        return Material(
          color: Colors.transparent,
          child: InkWell(
            onTap: () => _openShopping(context),
            borderRadius: BorderRadius.circular(20),
            child: Container(
              constraints: const BoxConstraints(minHeight: 180),
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
                borderRadius: BorderRadius.circular(20),
                border: Border.all(
                  color: scheme.outlineVariant.withValues(alpha: 0.5),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Icon(
                        Icons.shopping_cart_outlined,
                        size: 18,
                        color: scheme.primary,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          l10n.shopping,
                          style: textTheme.labelMedium?.copyWith(
                            color: scheme.onSurfaceVariant,
                            fontWeight: FontWeight.w700,
                          ),
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                      if (displayItems.isNotEmpty)
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: scheme.primaryContainer,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            '${displayItems.length}',
                            style: textTheme.labelSmall?.copyWith(
                              color: scheme.onPrimaryContainer,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (displayItems.isEmpty)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          l10n.allCaughtUp,
                          style: textTheme.titleSmall?.copyWith(
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          l10n.tapToAddItems,
                          style: textTheme.bodySmall?.copyWith(
                            color: scheme.onSurfaceVariant,
                          ),
                        ),
                      ],
                    )
                  else
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        for (final item in previewItems)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 2),
                            child: Row(
                              children: [
                                Semantics(
                                  button: true,
                                  label: l10n.checkOffItem(item.name),
                                  child: Tooltip(
                                    message: l10n.checkOffItem(item.name),
                                    child: InkWell(
                                      onTap: () => _toggleItem(context, item),
                                      borderRadius: BorderRadius.circular(20),
                                      child: SizedBox(
                                        width: 40,
                                        height: 40,
                                        child: Center(
                                          child: Icon(
                                            item.isRecipe
                                                ? Icons.restaurant_menu
                                                : Icons.radio_button_unchecked,
                                            size: 18,
                                            color: scheme.primary,
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    item.name,
                                    style: textTheme.bodySmall?.copyWith(
                                      fontWeight: FontWeight.w600,
                                    ),
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                  ),
                                ),
                                if (!item.isRecipe &&
                                    _formatQuantity(item).isNotEmpty) ...[
                                  const SizedBox(width: 4),
                                  Text(
                                    _formatQuantity(item),
                                    style: textTheme.labelSmall?.copyWith(
                                      color: scheme.onSurfaceVariant,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        if (remainingCount > 0)
                          Padding(
                            padding: const EdgeInsets.only(top: 2),
                            child: Text(
                              l10n.moreItemsCount(remainingCount),
                              style: textTheme.labelSmall?.copyWith(
                                color: scheme.primary,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                          ),
                      ],
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
