import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/cache_store.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/data/datasources/order_remote_datasource.dart';
import 'package:tawseel/features/customer_history/data/models/order_list_response_model.dart';
import 'package:tawseel/features/customer_history/data/models/order_summary_model.dart';
import 'package:tawseel/features/customer_history/data/repositories/order_repository_impl.dart';
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';
import 'package:tawseel/features/customer_history/domain/entities/history_order.dart';
import 'package:tawseel/features/customer_history/domain/usecases/list_orders_usecase.dart';
import 'package:tawseel/features/customer_order_details/presentation/cubit/order_details_cubit.dart';
import 'package:tawseel/features/customer_order_details/presentation/cubit/order_details_state.dart';

class MockOrderRemoteDataSource extends Mock implements OrderRemoteDataSource {}

OrderSummaryModel _model(int id) => OrderSummaryModel(
  id: id,
  formattedOrderId: '#SHP-$id',
  type: 'SHIPPING',
  status: 'PENDING',
  deliveryCost: 10,
  address: null,
  from: 'a',
  to: 'b',
  receiverPhone: '01000000000',
  receiverName: 'محمد',
  notes: null,
  createdAt: DateTime.utc(2026, 8, 11),
);

OrderSummaryModel _mixed({bool closed = false}) => OrderSummaryModel.fromJson({
  'id': 41,
  'formattedOrderId': '#SHP-41',
  'type': 'SHIPPING',
  'status': closed ? 'COMPLETED' : 'IN_PROGRESS',
  'createdAt': '2026-10-07T00:00:00Z',
  'DeliveryCost': '20.00',
  'vehicleType': 'CAR',
  'workflowVersion': 2,
  'pickupRevision': 4,
  'phase': closed ? 'CLOSED' : 'RETURNS',
  'originalDeliveryCost': '30.00',
  'pickupFinalizedAt': '2026-10-07T01:00:00Z',
  'returnsConfirmedAt': closed ? '2026-10-07T03:00:00Z' : null,
  'senderAddress': 'Original sender',
  'shipments': [
    for (var i = 1; i <= 2; i++)
      {
        'id': 100 + i,
        'sequence': i,
        'receiverName': 'Receiver $i',
        'receiverPhone': '01000000000',
        'receiverAddress': 'Address $i',
        'notes': 'Parcel',
        'collectedPrice': '3.00',
        'pickupStatus': 'PICKED_UP',
        'pickupDecidedAt': '2026-10-07T00:30:00Z',
        'status': i == 1 ? 'COMPLETED' : 'CANCELLED',
        'deliveredAt': i == 1 ? '2026-10-07T02:00:00Z' : null,
        'cancelReason': i == 2 ? 'REFUSED' : null,
        'cancelNote': null,
        'cancelledAt': i == 2 ? '2026-10-07T02:00:00Z' : null,
        'returnedAt': closed && i == 2 ? '2026-10-07T03:00:00Z' : null,
      },
  ],
});

void main() {
  late MockOrderRemoteDataSource remote;
  late CacheStore cache;
  late OrderRepositoryImpl repository;
  late OrdersHistoryStore history;
  late StorageService storage;

  setUp(() async {
    remote = MockOrderRemoteDataSource();
    SharedPreferences.setMockInitialValues({});
    cache = CacheStore(await SharedPreferences.getInstance());
    history = OrdersHistoryStore(await SharedPreferences.getInstance());
    storage = StorageService(await SharedPreferences.getInstance());
  });

  test('success on page 1 writes to cache and returns fresh data', () async {
    when(() => remote.listOrders(page: 1, limit: 20)).thenAnswer(
      (_) async => OrderListResponseModel(orders: [_model(1)], totalPages: 1),
    );
    final connectivity = ConnectivityCubit(
      initial: ConnectivityResult.wifi,
      stream: const Stream.empty(),
    );
    repository = OrderRepositoryImpl(
      remote,
      cache,
      connectivity,
      history,
      storage,
    );

    final result = await repository.listOrders(page: 1, limit: 20);

    expect(result, isA<Success<List<RemoteOrderSummary>>>());
    final cached = await cache.read(
      OrderRepositoryImpl.historyCacheKey,
      (j) => j,
    );
    expect(cached, isNotNull);
    connectivity.close();
  });

  test('failure while online returns Failure, does not read cache', () async {
    when(() => remote.listOrders(page: 1, limit: 20)).thenThrow(
      DioException(
        requestOptions: RequestOptions(path: '/x'),
        type: DioExceptionType.badResponse,
      ),
    );
    final connectivity = ConnectivityCubit(
      initial: ConnectivityResult.wifi,
      stream: const Stream.empty(),
    );
    repository = OrderRepositoryImpl(
      remote,
      cache,
      connectivity,
      history,
      storage,
    );

    final result = await repository.listOrders(page: 1, limit: 20);

    expect(result, isA<Failure<List<RemoteOrderSummary>>>());
    connectivity.close();
  });

  test(
    'failure while offline with a warm cache returns the cached Success',
    () async {
      await cache.save(OrderRepositoryImpl.historyCacheKey, {
        'orders': [_model(7).toEntity().toJson()],
      });
      when(() => remote.listOrders(page: 1, limit: 20)).thenThrow(
        DioException(
          requestOptions: RequestOptions(path: '/x'),
          type: DioExceptionType.connectionError,
        ),
      );
      final connectivity = ConnectivityCubit(
        initial: ConnectivityResult.none,
        stream: const Stream.empty(),
      );
      repository = OrderRepositoryImpl(
        remote,
        cache,
        connectivity,
        history,
        storage,
      );

      final result = await repository.listOrders(page: 1, limit: 20);

      expect(result, isA<Success<List<RemoteOrderSummary>>>());
      expect((result as Success).data.single.id, 7);
      connectivity.close();
    },
  );

  test('failure while offline with no cache returns Failure', () async {
    when(() => remote.listOrders(page: 1, limit: 20)).thenThrow(
      DioException(
        requestOptions: RequestOptions(path: '/x'),
        type: DioExceptionType.connectionError,
      ),
    );
    final connectivity = ConnectivityCubit(
      initial: ConnectivityResult.none,
      stream: const Stream.empty(),
    );
    repository = OrderRepositoryImpl(
      remote,
      cache,
      connectivity,
      history,
      storage,
    );

    final result = await repository.listOrders(page: 1, limit: 20);

    expect(result, isA<Failure<List<RemoteOrderSummary>>>());
    connectivity.close();
  });

  test('page 2 success does not overwrite the page-1 cache', () async {
    await cache.save(OrderRepositoryImpl.historyCacheKey, {
      'orders': [_model(1).toEntity().toJson()],
    });
    when(() => remote.listOrders(page: 2, limit: 20)).thenAnswer(
      (_) async => OrderListResponseModel(orders: [_model(2)], totalPages: 1),
    );
    final connectivity = ConnectivityCubit(
      initial: ConnectivityResult.wifi,
      stream: const Stream.empty(),
    );
    repository = OrderRepositoryImpl(
      remote,
      cache,
      connectivity,
      history,
      storage,
    );

    await repository.listOrders(page: 2, limit: 20);

    final cached = await cache.read(
      OrderRepositoryImpl.historyCacheKey,
      (j) => j,
    );
    expect((cached!.value['orders'] as List).single['id'], 1);
    connectivity.close();
  });

  test(
    'remote page-2 detail persists full workflow; restart/offline and delayed creation cannot regress it',
    () async {
      final prefs = await SharedPreferences.getInstance();
      final original = _model(41).toEntity().toHistoryOrder();
      history.addOrder(
        orderId: 41,
        type: OrderType.shipping,
        totalPrice: 30,
        details: original.details!,
      );
      when(() => remote.listOrders(page: 1, limit: 20)).thenAnswer(
        (_) async => OrderListResponseModel(
          orders: List.generate(20, (i) => _model(100 + i)),
          totalPages: 2,
        ),
      );
      when(() => remote.listOrders(page: 2, limit: 20)).thenAnswer(
        (_) async => OrderListResponseModel(orders: [_mixed()], totalPages: 2),
      );
      final online = ConnectivityCubit(
        initial: ConnectivityResult.wifi,
        stream: const Stream.empty(),
      );
      final repo = OrderRepositoryImpl(remote, cache, online, history, storage);
      final details = OrderDetailsCubit(
        history,
        ListOrdersUseCase(repo),
        cache,
        online,
      );
      await details.loadOrderDetails('41');
      final fresh = _mixed().toEntity().toHistoryOrder();
      expect((details.state as OrderDetailsSuccess).order, fresh);
      expect(history.detailFor(41), fresh);
      final restored = OrdersHistoryStore(prefs);
      expect(restored.detailFor(41), fresh);
      restored.addOrder(
        orderId: 41,
        type: OrderType.shipping,
        totalPrice: 30,
        details: original.details!,
      );
      expect(restored.detailFor(41), fresh);
      await cache.save(OrderRepositoryImpl.historyCacheKey, {
        'orders': [_model(41).toEntity().toJson()],
      });
      when(
        () => remote.listOrders(page: 1, limit: 20),
      ).thenThrow(StateError('offline'));
      final offline = ConnectivityCubit(
        initial: ConnectivityResult.none,
        stream: const Stream.empty(),
      );
      final offlineRepo = OrderRepositoryImpl(
        remote,
        cache,
        offline,
        restored,
        storage,
      );
      final offlineDetails = OrderDetailsCubit(
        restored,
        ListOrdersUseCase(offlineRepo),
        cache,
        offline,
      );
      await offlineDetails.loadOrderDetails('41');
      final snapshot = offlineDetails.state as OrderDetailsSuccess;
      expect(snapshot.isLocalSnapshot, isTrue);
      expect(snapshot.cachedAt, isNull);
      expect(snapshot.order, fresh);
      expect(OrdersHistoryStore(prefs).detailFor(41), fresh);
      when(() => remote.listOrders(page: 2, limit: 20)).thenAnswer(
        (_) async => OrderListResponseModel(
          orders: [_mixed(closed: true)],
          totalPages: 2,
        ),
      );
      await repo.listOrders(page: 2);
      final terminal = OrdersHistoryStore(prefs).detailFor(41)!;
      final shipping = terminal.details as ShippingOrderDetails;
      expect(terminal.totalPrice, 20);
      expect(shipping.workflow.pickupRevision, 4);
      expect(shipping.workflow.originalDeliveryCost, '30.00');
      expect(shipping.parentStatus, 'COMPLETED');
      expect(shipping.shipments.map((s) => s.status), [
        'COMPLETED',
        'CANCELLED',
      ]);
      expect(shipping.shipments.last.outcome.returnedAt, isNotNull);
      await details.close();
      await offlineDetails.close();
      await online.close();
      await offline.close();
    },
  );

  test(
    'late remote reads cannot overwrite newer per-order observations or a logged-out session',
    () async {
      final online = ConnectivityCubit(
        initial: ConnectivityResult.wifi,
        stream: const Stream.empty(),
      );
      final repo = OrderRepositoryImpl(remote, cache, online, history, storage);
      final old = Completer<OrderListResponseModel>();
      when(
        () => remote.listOrders(page: 2, limit: 20),
      ).thenAnswer((_) => old.future);
      final first = repo.listOrders(page: 2);
      when(() => remote.listOrders(page: 2, limit: 20)).thenAnswer(
        (_) async => OrderListResponseModel(
          orders: [_mixed(closed: true)],
          totalPages: 2,
        ),
      );
      await repo.listOrders(page: 2);
      old.complete(OrderListResponseModel(orders: [_mixed()], totalPages: 2));
      await first;
      expect(
        history.detailFor(41),
        _mixed(closed: true).toEntity().toHistoryOrder(),
      );
      final stale = Completer<OrderListResponseModel>();
      when(
        () => remote.listOrders(page: 2, limit: 20),
      ).thenAnswer((_) => stale.future);
      final read = repo.listOrders(page: 2);
      storage.beginLogout();
      stale.complete(
        OrderListResponseModel(orders: [_model(42)], totalPages: 2),
      );
      expect(await read, isA<Failure<List<RemoteOrderSummary>>>());
      expect(history.detailFor(42), isNull);
      await online.close();
    },
  );
}
