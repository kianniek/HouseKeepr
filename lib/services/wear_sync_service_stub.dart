import '../cubits/shopping_cubit.dart';
import '../models/grocery_item.dart';

/// Web stub for [WearSyncService] so `health_keepr` is not pulled into the
/// web build via Wear OS sync.
class WearSyncService {
  WearSyncService._();
  static final WearSyncService instance = WearSyncService._();

  Future<void> init({
    required ShoppingCubit shoppingCubit,
    required String householdId,
  }) async {}

  void scheduleShoppingSnapshot(List<GroceryItem> items) {}

  Future<void> processPendingMutations() async {}

  Future<void> pushAllSnapshots() async {}

  Future<void> dispose() async {}
}
