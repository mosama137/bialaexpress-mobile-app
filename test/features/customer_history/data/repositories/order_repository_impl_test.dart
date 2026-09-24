import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/cache_store.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/features/customer_history/data/datasources/order_remote_datasource.dart';
import 'package:tawseel/features/customer_history/data/models/order_list_response_model.dart';
import 'package:tawseel/features/customer_history/data/models/order_summary_model.dart';
import 'package:tawseel/features/customer_history/data/repositories/order_repository_impl.dart';
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';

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

void main() {
  late MockOrderRemoteDataSource remote;
  late CacheStore cache;
  late OrderRepositoryImpl repository;

  setUp(() async {
    remote = MockOrderRemoteDataSource();
    SharedPreferences.setMockInitialValues({});
    cache = CacheStore(await SharedPreferences.getInstance());
  });

  test('success on page 1 writes to cache and returns fresh data', () async {
    when(() => remote.listOrders(page: 1, limit: 20))
        .thenAnswer((_) async => OrderListResponseModel(orders: [_model(1)], totalPages: 1));
    final connectivity = ConnectivityCubit(initial: ConnectivityResult.wifi, stream: const Stream.empty());
    repository = OrderRepositoryImpl(remote, cache, connectivity);

    final result = await repository.listOrders(page: 1, limit: 20);

    expect(result, isA<Success<List<RemoteOrderSummary>>>());
    final cached = await cache.read(OrderRepositoryImpl.historyCacheKey, (j) => j);
    expect(cached, isNotNull);
    connectivity.close();
  });

  test('failure while online returns Failure, does not read cache', () async {
    when(() => remote.listOrders(page: 1, limit: 20)).thenThrow(
      DioException(requestOptions: RequestOptions(path: '/x'), type: DioExceptionType.badResponse),
    );
    final connectivity = ConnectivityCubit(initial: ConnectivityResult.wifi, stream: const Stream.empty());
    repository = OrderRepositoryImpl(remote, cache, connectivity);

    final result = await repository.listOrders(page: 1, limit: 20);

    expect(result, isA<Failure<List<RemoteOrderSummary>>>());
    connectivity.close();
  });

  test('failure while offline with a warm cache returns the cached Success', () async {
    await cache.save(OrderRepositoryImpl.historyCacheKey, {
      'orders': [_model(7).toEntity().toJson()],
    });
    when(() => remote.listOrders(page: 1, limit: 20)).thenThrow(
      DioException(requestOptions: RequestOptions(path: '/x'), type: DioExceptionType.connectionError),
    );
    final connectivity = ConnectivityCubit(initial: ConnectivityResult.none, stream: const Stream.empty());
    repository = OrderRepositoryImpl(remote, cache, connectivity);

    final result = await repository.listOrders(page: 1, limit: 20);

    expect(result, isA<Success<List<RemoteOrderSummary>>>());
    expect((result as Success).data.single.id, 7);
    connectivity.close();
  });

  test('failure while offline with no cache returns Failure', () async {
    when(() => remote.listOrders(page: 1, limit: 20)).thenThrow(
      DioException(requestOptions: RequestOptions(path: '/x'), type: DioExceptionType.connectionError),
    );
    final connectivity = ConnectivityCubit(initial: ConnectivityResult.none, stream: const Stream.empty());
    repository = OrderRepositoryImpl(remote, cache, connectivity);

    final result = await repository.listOrders(page: 1, limit: 20);

    expect(result, isA<Failure<List<RemoteOrderSummary>>>());
    connectivity.close();
  });

  test('page 2 success does not overwrite the page-1 cache', () async {
    await cache.save(OrderRepositoryImpl.historyCacheKey, {
      'orders': [_model(1).toEntity().toJson()],
    });
    when(() => remote.listOrders(page: 2, limit: 20))
        .thenAnswer((_) async => OrderListResponseModel(orders: [_model(2)], totalPages: 1));
    final connectivity = ConnectivityCubit(initial: ConnectivityResult.wifi, stream: const Stream.empty());
    repository = OrderRepositoryImpl(remote, cache, connectivity);

    await repository.listOrders(page: 2, limit: 20);

    final cached = await cache.read(OrderRepositoryImpl.historyCacheKey, (j) => j);
    expect((cached!.value['orders'] as List).single['id'], 1);
    connectivity.close();
  });
}
