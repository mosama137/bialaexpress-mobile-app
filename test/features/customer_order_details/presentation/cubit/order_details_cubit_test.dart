import 'package:bloc_test/bloc_test.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/cache_store.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/data/repositories/order_repository_impl.dart';
import 'package:tawseel/features/customer_history/domain/entities/history_order.dart';
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';
import 'package:tawseel/features/customer_history/domain/usecases/cancel_order_usecase.dart';
import 'package:tawseel/features/customer_history/domain/usecases/list_orders_usecase.dart';
import 'package:tawseel/features/customer_order_details/presentation/cubit/order_details_cubit.dart';
import 'package:tawseel/features/customer_order_details/presentation/cubit/order_details_state.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_state.dart';

class MockListOrdersUseCase extends Mock implements ListOrdersUseCase {}

class MockCancelOrderUseCase extends Mock implements CancelOrderUseCase {}

RemoteOrderSummary _summary(int id) => RemoteOrderSummary(
      id: id,
      formattedOrderId: '#SHP-$id',
      type: 'SHIPPING',
      status: 'PENDING',
      deliveryCost: 10,
      address: null,
      from: 'a',
      to: 'b',
      receiverPhone: '01000000000',
      receiverName: 'م',
      notes: null,
      createdAt: DateTime.utc(2026, 8, 11),
    );


RemoteOrderSummary _shoppingSummary(int id) => RemoteOrderSummary(
  id: id,
  formattedOrderId: '#SHP-$id',
  type: 'SHOPPING',
  status: 'PENDING',
  deliveryCost: 30,
  receiverPhone: '01000000000',
  receiverName: 'م',
  receiverAddress: 'شارع المعادي',
  createdAt: DateTime.utc(2026, 8, 11),
  shops: const [
    ShopPlace(name: 'كارفور', items: [ShopItem(name: 'أرز', quantity: 3)]),
  ],
);

void main() {
  late MockListOrdersUseCase listOrders;
  late OrdersHistoryStore store;
  late CacheStore cache;
  late ConnectivityCubit connectivity;

  setUp(() async {
    listOrders = MockListOrdersUseCase();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    store = OrdersHistoryStore(prefs);
    cache = CacheStore(prefs);
  });

  blocTest<OrderDetailsCubit, OrderDetailsState>(
    'match found while offline with a warm cache sets cachedAt',
    setUp: () async {
      connectivity = ConnectivityCubit(initial: ConnectivityResult.none, stream: const Stream.empty());
      await cache.save(OrderRepositoryImpl.historyCacheKey, {});
      when(() => listOrders.call(page: 1, limit: 20)).thenAnswer((_) async => Success([_summary(5)]));
    },
    build: () => OrderDetailsCubit(store, listOrders, cache, connectivity),
    act: (cubit) => cubit.loadOrderDetails('5'),
    expect: () => [
      isA<OrderDetailsLoading>(),
      isA<OrderDetailsSuccess>().having((s) => s.cachedAt, 'cachedAt', isNotNull),
    ],
    tearDown: () => connectivity.close(),
  );

  blocTest<OrderDetailsCubit, OrderDetailsState>(
    'match found while online sets cachedAt to null',
    setUp: () {
      connectivity = ConnectivityCubit(initial: ConnectivityResult.wifi, stream: const Stream.empty());
      when(() => listOrders.call(page: 1, limit: 20)).thenAnswer((_) async => Success([_summary(5)]));
    },
    build: () => OrderDetailsCubit(store, listOrders, cache, connectivity),
    act: (cubit) => cubit.loadOrderDetails('5'),
    expect: () => [
      isA<OrderDetailsLoading>(),
      isA<OrderDetailsSuccess>().having((s) => s.cachedAt, 'cachedAt', isNull),
    ],
    tearDown: () => connectivity.close(),
  );

  test('fresh remote shopping detail keeps the locally cached image', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final store = OrdersHistoryStore(prefs);
    store.addOrder(
      orderId: 7,
      type: OrderType.shopping,
      totalPrice: 30,
      details: const ShoppingOrderDetails(
        receiverName: 'م',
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
    final list = MockListOrdersUseCase();
    when(
      () => list.call(page: 1, limit: 20),
    ).thenAnswer((_) async => Success([_shoppingSummary(7)]));
    connectivity = ConnectivityCubit(
      initial: ConnectivityResult.wifi,
      stream: const Stream.empty(),
    );
    final cubit = OrderDetailsCubit(
      store,
      list,
      CacheStore(prefs),
      connectivity,
    );

    await cubit.loadOrderDetails('7');

    final order = (cubit.state as OrderDetailsSuccess).order;
    final details = order.details as ShoppingOrderDetails;
    expect(details.places.single.category, 'سوبرماركت');
    expect(
      details.places.single.items.single.imgUrl,
      'https://example.test/rice.webp',
    );
    await cubit.close();
    await connectivity.close();
  });

  test('cancelOrder calls use case, notifies store, and reloads order', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final localStore = OrdersHistoryStore(prefs);
    final list = MockListOrdersUseCase();
    final cancel = MockCancelOrderUseCase();
    when(
      () => list.call(page: 1, limit: 20),
    ).thenAnswer((_) async => Success([_summary(9)]));
    when(() => cancel.call(9)).thenAnswer((_) async => const Success(null));

    connectivity = ConnectivityCubit(
      initial: ConnectivityResult.wifi,
      stream: const Stream.empty(),
    );
    final cubit = OrderDetailsCubit(
      localStore,
      list,
      CacheStore(prefs),
      connectivity,
      cancelOrderUseCase: cancel,
    );

    var notified = false;
    final sub = localStore.onOrderCreated.listen((_) => notified = true);

    await cubit.loadOrderDetails('9');
    final err = await cubit.cancelOrder('9');

    expect(err, isNull);
    expect(notified, isTrue);
    verify(() => cancel.call(9)).called(1);
    verify(() => list.call(page: 1, limit: 20)).called(2);

    await sub.cancel();
    await cubit.close();
    await connectivity.close();
  });
}
