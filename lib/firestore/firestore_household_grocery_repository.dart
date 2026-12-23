import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';

import '../models/grocery_item.dart';

class FirestoreHouseholdGroceryRepository {
  final FirebaseFirestore firestore;
  final String householdId;

  FirestoreHouseholdGroceryRepository(
    this.firestore, {
    required this.householdId,
  });

  CollectionReference<Map<String, dynamic>> get _col => firestore
      .collection('households')
      .doc(householdId)
      .collection('groceries');

  Future<List<GroceryItem>> loadItems() async {
    try {
      debugPrint(
        'FirestoreHouseholdGroceryRepository.loadItems: households/$householdId/groceries',
      );
      final snap = await _col.get();
      return snap.docs.map((d) {
        final m = Map<String, dynamic>.from(d.data());
        m['id'] = d.id;
        final ts = d.data()['serverUpdateTimestamp'];
        if (ts is Timestamp) {
          m['serverVersion'] = ts.millisecondsSinceEpoch;
        }
        return GroceryItem.fromMap(m);
      }).toList();
    } catch (e) {
      debugPrint('FirestoreHouseholdGroceryRepository.loadItems failed: $e');
      rethrow;
    }
  }

  Future<void> saveItem(GroceryItem item) async {
    final data = item.toMap();
    final id = item.id;
    // Add a server-side timestamp so clients can track server version and
    // resolve conflicts deterministically when needed.
    data['serverUpdateTimestamp'] = FieldValue.serverTimestamp();
    try {
      debugPrint(
        'FirestoreHouseholdGroceryRepository.saveItem: households/$householdId/groceries/$id',
      );
      await _col.doc(id).set(data, SetOptions(merge: true));
    } catch (e) {
      debugPrint('FirestoreHouseholdGroceryRepository.saveItem failed: $e');
      rethrow;
    }
  }

  Future<void> deleteItem(String id) async {
    try {
      debugPrint(
        'FirestoreHouseholdGroceryRepository.deleteItem: households/$householdId/groceries/$id',
      );
      await _col.doc(id).delete();
    } catch (e) {
      debugPrint('FirestoreHouseholdGroceryRepository.deleteItem failed: $e');
      rethrow;
    }
  }

  Future<void> saveItemsBatch(List<GroceryItem> items) async {
    if (items.isEmpty) return;
    const chunkSize = 500;
    try {
      for (var i = 0; i < items.length; i += chunkSize) {
        final end = (i + chunkSize < items.length)
            ? i + chunkSize
            : items.length;
        final chunk = items.sublist(i, end);
        final batch = firestore.batch();
        for (final item in chunk) {
          final data = item.toMap();
          data['serverUpdateTimestamp'] = FieldValue.serverTimestamp();
          batch.set(_col.doc(item.id), data, SetOptions(merge: true));
        }
        debugPrint(
          'FirestoreHouseholdGroceryRepository.saveItemsBatch: households/$householdId/groceries (${chunk.length} items)',
        );
        await batch.commit();
      }
    } catch (e) {
      debugPrint(
        'FirestoreHouseholdGroceryRepository.saveItemsBatch failed: $e',
      );
      rethrow;
    }
  }

  Future<void> deleteItemsBatch(List<String> ids) async {
    if (ids.isEmpty) return;
    const chunkSize = 500;
    try {
      for (var i = 0; i < ids.length; i += chunkSize) {
        final end = (i + chunkSize < ids.length) ? i + chunkSize : ids.length;
        final chunk = ids.sublist(i, end);
        final batch = firestore.batch();
        for (final id in chunk) {
          batch.delete(_col.doc(id));
        }
        debugPrint(
          'FirestoreHouseholdGroceryRepository.deleteItemsBatch: households/$householdId/groceries (${chunk.length} items)',
        );
        await batch.commit();
      }
    } catch (e) {
      debugPrint(
        'FirestoreHouseholdGroceryRepository.deleteItemsBatch failed: $e',
      );
      rethrow;
    }
  }
}
