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
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';
import 'package:tawseel/features/customer_history/domain/usecases/list_orders_usecase.dart';
import 'package:tawseel/features/customer_order_details/presentation/cubit/order_details_cubit.dart';
import 'package:tawseel/features/customer_order_details/presentation/cubit/order_details_state.dart';

class MockListOrdersUseCase extends Mock implements ListOrdersUseCase {}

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
}
