import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/domain/entities/history_order.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_state.dart';

void main() {
  test('detail cached before a restart is still readable after one (SharedPreferences roundtrip)', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();

    OrdersHistoryStore(prefs).addOrder(
      orderId: 42,
      type: OrderType.shopping,
      totalPrice: 55.5,
      details: const ShoppingOrderDetails(
        receiverName: 'أحمد',
        receiverPhone: '01000000000',
        address: 'شارع المعادي',
        places: [
          ShopPlace(name: 'سوبرماركت', items: [ShopItem(name: 'أرز', quantity: 2)]),
        ],
      ),
    );

    // New store instance over the same prefs = simulates an app restart.
    final restored = OrdersHistoryStore(prefs).detailFor(42);

    expect(restored, isNotNull);
    expect(restored!.totalPrice, 55.5);
    final details = restored.details as ShoppingOrderDetails;
    expect(details.receiverName, 'أحمد');
    expect(details.places.single.name, 'سوبرماركت');
    expect(details.places.single.items.single.name, 'أرز');
  });
}
