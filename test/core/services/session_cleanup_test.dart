import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/cache_store.dart';
import 'package:tawseel/core/services/notification_store.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/domain/entities/history_order.dart';
import 'package:tawseel/features/customer_history/domain/usecases/create_order_usecase.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_cubit.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_state.dart';

class _MockCreateOrderUseCase extends Mock implements CreateOrderUseCase {}

void main() {
  test('clearSession wipes cart, order history and offline cache while preserving deviceId and onboarding', () async {
    SharedPreferences.setMockInitialValues({
      'is_onboarding_completed': true,
      'offline_cache_history_orders': '{"cachedAt":"2026-01-01T00:00:00Z","data":{}}',
    });
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    final cacheStore = CacheStore(prefs);
    final historyStore = OrdersHistoryStore(prefs, storage);
    final shopCubit = ShopCubit(
      historyStore,
      _MockCreateOrderUseCase(),
      storage,
    );
    addTearDown(() async {
      await shopCubit.close();
      historyStore.dispose();
      storage.dispose();
    });

    final deviceId = await storage.getDeviceId();
    await storage.saveUserProfile(
      userId: 10,
      fullName: 'User A',
      phoneNumber: '01000000001',
    );
    await storage.setUserRole('customer');
    shopCubit.addOrMergePlace('كارفور', const [
      ShopItem(name: 'أرز', quantity: 1),
    ]);
    historyStore.addOrder(
      orderId: 500,
      type: OrderType.shopping,
      totalPrice: 40,
      details: const ShoppingOrderDetails(
        receiverName: 'User A',
        receiverPhone: '01000000001',
        address: 'Address A',
        places: [],
      ),
    );
    await cacheStore.save('custom_key', {'a': 1});

    expect(shopCubit.state.cart, isNotEmpty);
    expect(historyStore.detailFor(500), isNotNull);
    expect(storage.getCartJson(), isNotNull);

    await storage.clearSession();

    expect(shopCubit.state.cart, isEmpty);
    expect(historyStore.detailFor(500), isNull);
    expect(storage.getCartJson(), isNull);
    expect(await cacheStore.read('custom_key', (j) => j), isNull);
    expect(storage.isOnboardingCompleted(), isTrue);
    expect(await storage.getDeviceId(), deviceId);
  });

  test('switching userId clears previous user cart and history snapshots', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    final historyStore = OrdersHistoryStore(prefs, storage);
    final shopCubit = ShopCubit(
      historyStore,
      _MockCreateOrderUseCase(),
      storage,
    );
    addTearDown(() async {
      await shopCubit.close();
      historyStore.dispose();
      storage.dispose();
    });

    await storage.saveUserProfile(
      userId: 1,
      fullName: 'User 1',
      phoneNumber: '01000000001',
    );
    shopCubit.addOrMergePlace('صيدلية', const [
      ShopItem(name: 'بنادول', quantity: 1),
    ]);
    expect(shopCubit.state.cart, hasLength(1));

    await storage.saveUserProfile(
      userId: 2,
      fullName: 'User 2',
      phoneNumber: '01000000002',
    );

    expect(shopCubit.state.cart, isEmpty);
    expect(storage.getCartJson(), isNull);
  });

  test('OrdersHistoryStore caps stored orders at maxStoredOrders keeping active orders first', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = OrdersHistoryStore(prefs);
    addTearDown(store.dispose);

    final batch = <HistoryOrder>[
      const HistoryOrder(
        orderId: '1',
        type: OrderType.shipping,
        status: 'قيد التنفيذ',
        date: '2026-01-01',
        totalPrice: 20,
        isActive: true,
      ),
      for (var id = 2; id <= OrdersHistoryStore.maxStoredOrders + 25; id++)
        HistoryOrder(
          orderId: '$id',
          type: OrderType.shipping,
          status: 'مكتمل',
          date: '2026-01-02',
          totalPrice: 20,
          isActive: false,
        ),
    ];

    await store.upsertRemote(batch, isCurrentSession: () => true);

    expect(store.orders.length, OrdersHistoryStore.maxStoredOrders);
    // Active order #1 is retained despite having the smallest ID.
    expect(store.detailFor(1), isNotNull);
    // Most recent completed order is retained.
    expect(
      store.detailFor(OrdersHistoryStore.maxStoredOrders + 25),
      isNotNull,
    );
    // Oldest completed order #2 was evicted.
    expect(store.detailFor(2), isNull);

    // Persisted JSON is also bounded.
    final raw = prefs.getString('orders_history_detail')!;
    final decoded = jsonDecode(raw) as Map<String, dynamic>;
    expect(decoded.length, OrdersHistoryStore.maxStoredOrders);
  });

  test('NotificationStore emits change events when notifications are added or read', () async {
    SharedPreferences.setMockInitialValues({'user_id': 42});
    final prefs = await SharedPreferences.getInstance();
    final store = NotificationStore(prefs);
    addTearDown(store.dispose);

    var events = 0;
    final sub = store.changes!.listen((_) => events++);
    addTearDown(sub.cancel);

    await store.add(
      AppNotification(
        title: 'تحديث',
        body: 'تم قبول طلبك',
        receivedAt: DateTime(2026, 12, 3),
      ),
    );
    await store.markAllRead();
    await Future<void>.delayed(Duration.zero);

    expect(events, 2);
    expect(store.unreadCount, 0);
  });
}
