import 'package:flutter/material.dart';

import '../../../../core/extensions.dart';
import '../../../../core/quantity_unit_formatter.dart';
import '../../../../cubits/shopping_cubit.dart';
import '../../../../generated/app_localizations.dart';
import '../../../../models/grocery_item.dart';

class RecentlyDeletedTile extends StatelessWidget {
  final GroceryItem item;
  final VoidCallback onRestore;
  final VoidCallback onDeleteForever;

  const RecentlyDeletedTile({
    super.key,
    required this.item,
    required this.onRestore,
    required this.onDeleteForever,
  });

  static String _formatAgo(AppLocalizations l10n, Duration d) {
    if (d.inMinutes < 1) return l10n.justNow;
    if (d.inHours < 1) return l10n.minutesAgo(d.inMinutes);
    if (d.inDays < 1) return l10n.hoursAgo(d.inHours);
    return d.inDays == 1 ? l10n.oneDayAgo : l10n.daysAgo(d.inDays);
  }

  static String _formatLeft(AppLocalizations l10n, Duration d) {
    if (d.inDays >= 1) {
      return d.inDays == 1 ? l10n.oneDayLeft : l10n.daysLeft(d.inDays);
    }
    if (d.inHours >= 1) return l10n.hoursLeft(d.inHours);
    return l10n.lessThanHourLeft;
  }

  Future<bool?> _confirmPermanentDelete(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final displayName = item.name.isEmpty ? l10n.unnamedItem : item.name;
    return showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text(l10n.deleteItemForeverTitle),
        content: Text(l10n.deleteItemForeverMessage(displayName)),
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
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final now = DateTime.now();
    final deletedAt = ShoppingCubit.deletedMoment(item);
    final ago = now.difference(deletedAt);
    final left = deletedAt.add(ShoppingCubit.deletedRetention).difference(now);

    final qty = item.quantity % 1 == 0
        ? item.quantity.toInt().toString()
        : item.quantity.toTrimmedFixed(2);
    final unit = formatQuantityUnit(item.unit, item.quantity);
    final qtyLabel = unit == null || unit.isEmpty ? '×$qty' : '$qty $unit';

    return Dismissible(
      key: ValueKey('dismiss_${item.id}'),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) => _confirmPermanentDelete(context),
      background: Container(
        alignment: Alignment.centerRight,
        color: scheme.error,
        padding: const EdgeInsets.symmetric(horizontal: 16),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.end,
          children: [
            Text(l10n.deleteForever, style: TextStyle(color: scheme.onError)),
            const SizedBox(width: 8),
            Icon(Icons.delete_forever, color: scheme.onError),
          ],
        ),
      ),
      onDismissed: (_) => onDeleteForever(),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: scheme.surfaceContainerHighest,
          child: Text(item.category.emoji),
        ),
        title: Text(
          item.name.isEmpty ? l10n.unnamedItem : item.name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        subtitle: Text(
          '$qtyLabel · ${l10n.deletedTimeAgo(_formatAgo(l10n, ago))} · ${_formatLeft(l10n, left)}',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        trailing: IconButton(
          tooltip: l10n.restore,
          icon: const Icon(Icons.restore),
          onPressed: onRestore,
        ),
      ),
    );
  }
}
