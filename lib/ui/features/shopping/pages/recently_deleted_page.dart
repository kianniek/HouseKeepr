import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../cubits/shopping_cubit.dart';
import '../../../../generated/app_localizations.dart';
import '../../../../models/grocery_item.dart';
import '../../../common/widgets/empty_state.dart';
import '../../../common/widgets/undo_toast.dart';
import '../widgets/recently_deleted_tile.dart';

/// Lists shopping items deleted within the last
/// [ShoppingCubit.deletedRetention] and lets the user restore them or delete
/// them forever. Expects a [ShoppingCubit] above it in the tree.
class RecentlyDeletedPage extends StatelessWidget {
  const RecentlyDeletedPage({super.key});

  Future<void> _restore(BuildContext context, GroceryItem item) async {
    final l10n = AppLocalizations.of(context);
    final cubit = context.read<ShoppingCubit>();
    final originalDeletedAt = ShoppingCubit.deletedMoment(item);
    await cubit.restoreItems([item.id], uncheck: true);
    if (!context.mounted) return;
    showUndoToast(
      context,
      icon: Icons.restore,
      message: item.name.isEmpty
          ? l10n.itemRestored
          : l10n.namedItemRestored(item.name),
      onUndo: () => cubit.deleteItem(item.id, deletedAt: originalDeletedAt),
    );
  }

  Future<void> _restoreAll(
    BuildContext context,
    List<GroceryItem> items,
  ) async {
    final l10n = AppLocalizations.of(context);
    final cubit = context.read<ShoppingCubit>();
    final originals = {
      for (final i in items) i.id: ShoppingCubit.deletedMoment(i),
    };
    await cubit.restoreItems(originals.keys.toList(), uncheck: true);
    if (!context.mounted) return;
    showUndoToast(
      context,
      icon: Icons.restore,
      message: items.length == 1
          ? l10n.oneItemRestored
          : l10n.itemsRestored(items.length),
      onUndo: () async {
        for (final entry in originals.entries) {
          await cubit.deleteItem(entry.key, deletedAt: entry.value);
        }
      },
    );
  }

  Future<void> _emptyAll(BuildContext context, List<GroceryItem> items) async {
    final l10n = AppLocalizations.of(context);
    final cubit = context.read<ShoppingCubit>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.emptyRecentlyDeletedTitle),
        content: Text(
          items.length == 1
              ? l10n.emptyRecentlyDeletedSingle
              : l10n.emptyRecentlyDeletedMultiple(items.length),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: Text(l10n.cancel),
          ),
          FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: Theme.of(ctx).colorScheme.error,
              foregroundColor: Theme.of(ctx).colorScheme.onError,
            ),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: Text(l10n.deleteForever),
          ),
        ],
      ),
    );
    if (confirmed == true) {
      await cubit.permanentlyDelete(items.map((i) => i.id).toList());
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    return BlocBuilder<ShoppingCubit, ShoppingState>(
      buildWhen: (prev, curr) => prev.recentlyDeleted != curr.recentlyDeleted,
      builder: (context, state) {
        final items = state.recentlyDeleted;
        return Scaffold(
          appBar: AppBar(
            title: Text(l10n.recentlyDeleted),
            actions: [
              if (items.isNotEmpty)
                PopupMenuButton<String>(
                  onSelected: (value) {
                    if (value == 'restoreAll') {
                      _restoreAll(context, items);
                    } else if (value == 'empty') {
                      _emptyAll(context, items);
                    }
                  },
                  itemBuilder: (context) => [
                    PopupMenuItem(
                      value: 'restoreAll',
                      child: Row(
                        children: [
                          const Icon(Icons.restore, size: 20),
                          const SizedBox(width: 8),
                          Text(l10n.restoreAll),
                        ],
                      ),
                    ),
                    PopupMenuItem(
                      value: 'empty',
                      child: Row(
                        children: [
                          const Icon(Icons.delete_forever, size: 20),
                          const SizedBox(width: 8),
                          Text(l10n.empty),
                        ],
                      ),
                    ),
                  ],
                ),
            ],
          ),
          body: SafeArea(
            child: Column(
              children: [
                const _RetentionBanner(),
                Expanded(
                  child: items.isEmpty
                      ? EmptyStateWidget(
                          icon: Icons.delete_outline,
                          message: l10n.noRecentlyDeletedItems,
                          subMessage: l10n.noRecentlyDeletedSubMessage,
                        )
                      : ListView.separated(
                          itemCount: items.length,
                          separatorBuilder: (_, _) => const Divider(height: 1),
                          itemBuilder: (context, index) {
                            final item = items[index];
                            return RecentlyDeletedTile(
                              key: ValueKey('deleted_${item.id}'),
                              item: item,
                              onRestore: () => _restore(context, item),
                              onDeleteForever: () => context
                                  .read<ShoppingCubit>()
                                  .permanentlyDelete([item.id]),
                            );
                          },
                        ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _RetentionBanner extends StatelessWidget {
  const _RetentionBanner();

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      width: double.infinity,
      color: scheme.surfaceContainerHighest.withValues(alpha: 0.5),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
      child: Row(
        children: [
          Icon(Icons.info_outline, size: 18, color: scheme.onSurfaceVariant),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              AppLocalizations.of(context).recentlyDeletedRetentionBanner,
              style: Theme.of(
                context,
              ).textTheme.bodySmall?.copyWith(color: scheme.onSurfaceVariant),
            ),
          ),
        ],
      ),
    );
  }
}
