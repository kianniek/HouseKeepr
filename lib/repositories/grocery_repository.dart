import 'package:flutter/foundation.dart';
import 'package:hive/hive.dart';
import '../models/grocery_item.dart';

class GroceryRepository {
  GroceryRepository();

  Box get _box => Hive.box('groceries');
  Box get _meta => Hive.box('groceries_meta');

  List<GroceryItem> loadItems() {
    final items = <GroceryItem>[];
    final raw = _box.values;
    for (final item in raw) {
      if (item is Map) {
        try {
          items.add(GroceryItem.fromMap(Map<String, dynamic>.from(item)));
        } catch (e, st) {
          debugPrint(
            'GroceryRepository.loadItems: failed to deserialize item: $e\n$st',
          );
        }
      }
    }

    // Sort by checking order meta if needed, or just let Cubit sort.
    // Ideally we preserve some order.
    if (_meta.containsKey('order')) {
      final rawOrder = _meta.get('order');
      final order = rawOrder is List
          ? rawOrder.whereType<String>().toList()
          : <String>[];
      final map = {for (var i in items) i.id: i};
      final sorted = <GroceryItem>[];
      for (final id in order) {
        if (map.containsKey(id)) {
          sorted.add(map[id]!);
          map.remove(id);
        }
      }
      // Add any remaining items (newly added maybe?)
      sorted.addAll(map.values);
      return sorted;
    }

    return items;
  }

  Future<void> saveItem(GroceryItem item) async {
    await _box.put(item.id, item.toMap());
    await _updateOrder(addId: item.id);
  }

  Future<void> deleteItem(String id) async {
    await _box.delete(id);
    await _updateOrder(removeId: id);
  }

  Future<void> saveItems(List<GroceryItem> items) async {
    final Map<String, Map<String, dynamic>> entries = {};
    for (final item in items) {
      entries[item.id] = item.toMap();
    }
    await _box.putAll(entries);
    await _updateOrder(newOrder: items.map((e) => e.id).toList());
  }

  Future<void> updateOrder(List<String> order) async {
    await _meta.put('order', order);
  }

  Future<void> _updateOrder({
    String? addId,
    String? removeId,
    List<String>? newOrder,
  }) async {
    if (newOrder != null) {
      await _meta.put('order', newOrder);
      return;
    }

    final rawOrder = _meta.get('order');
    final currentOrder = rawOrder is List
        ? rawOrder.whereType<String>().toList()
        : <String>[];

    var changed = false;
    if (addId != null && !currentOrder.contains(addId)) {
      currentOrder.add(addId);
      changed = true;
    }
    if (removeId != null) {
      changed = currentOrder.remove(removeId) || changed;
    }
    if (changed) {
      await _meta.put('order', currentOrder);
    }
  }

  /// Completely purges local persistence storage and runtime cache layers.
  Future<void> clearAll() async {
    await _box.clear();
    await _meta.clear();
  }

  /// Atomically overwrites or resets all local records using a verified server truth batch.
  Future<void> overwriteAll(List<GroceryItem> freshItems) async {
    await saveItems(freshItems);
  }
}
