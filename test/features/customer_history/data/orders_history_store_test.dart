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
          ShopPlace(
            name: 'سوبرماركت',
            paidAmount: '125.50',
            items: [
              ShopItem(
                name: 'أرز',
                quantity: 2,
                imgUrl: 'https://example.test/rice.webp',
              ),
            ],
          ),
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
    expect(details.places.single.paidAmount, '125.50');
    expect(details.paidTotalCents, 12550);
    expect(details.places.single.items.single.name, 'أرز');
    expect(
      details.places.single.items.single.imgUrl,
      'https://example.test/rice.webp',
    );
  });

  test('remote refresh keeps the local product image and category', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = OrdersHistoryStore(prefs);
    store.addOrder(
      orderId: 7,
      type: OrderType.shopping,
      totalPrice: 30,
      details: const ShoppingOrderDetails(
        receiverName: 'أحمد',
        receiverPhone: '01000000000',
        address: 'شارع المعادي',
        places: [
          ShopPlace(
            name: 'كارفور',
            category: 'سوبرماركت',
            items: [
              ShopItem(
                name: 'أرز',
                quantity: 2,
                imgUrl: 'https://example.test/rice.webp',
              ),
            ],
          ),
        ],
      ),
    );

    await store.upsertRemote([
      const HistoryOrder(
        orderId: '7',
        type: OrderType.shopping,
        status: 'قيد التنفيذ',
        date: 'الآن',
        totalPrice: 30,
        isActive: true,
        details: ShoppingOrderDetails(
          receiverName: 'أحمد',
          receiverPhone: '01000000000',
          address: 'شارع المعادي',
          places: [
            ShopPlace(
              name: 'كارفور',
              paidAmount: '120.00',
              items: [ShopItem(name: 'أرز', quantity: 3)],
            ),
          ],
        ),
      ),
    ], isCurrentSession: () => true);

    final details = store.detailFor(7)!.details as ShoppingOrderDetails;
    final place = details.places.single;
    expect(place.category, 'سوبرماركت');
    expect(place.paidAmount, '120.00');
    expect(details.paidTotalCents, 12000);
    expect(place.items.single.quantity, 3);
    expect(place.items.single.imgUrl, 'https://example.test/rice.webp');
  });

}
