import 'dart:async';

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
import 'package:tawseel/features/customer_history/domain/usecases/cancel_order_usecase.dart';
import 'package:tawseel/features/customer_history/domain/usecases/list_orders_usecase.dart';
import 'package:tawseel/features/customer_history/presentation/cubit/history_cubit.dart';
import 'package:tawseel/features/customer_history/presentation/cubit/history_state.dart';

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

void main() {
  late MockListOrdersUseCase listOrders;
  late MockCancelOrderUseCase cancelOrder;
  late OrdersHistoryStore store;
  late CacheStore cache;
  late ConnectivityCubit connectivity;

  setUp(() async {
    listOrders = MockListOrdersUseCase();
    cancelOrder = MockCancelOrderUseCase();
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    store = OrdersHistoryStore(prefs);
    cache = CacheStore(prefs);
  });

  blocTest<HistoryCubit, HistoryState>(
    'loadHistory while online sets cachedAt to null',
    setUp: () {
      connectivity = ConnectivityCubit(
        initial: ConnectivityResult.wifi,
        stream: const Stream.empty(),
      );
      when(
        () => listOrders.call(page: 1, limit: 20),
      ).thenAnswer((_) async => Success([_summary(1)]));
    },
    build: () =>
        HistoryCubit(listOrders, cancelOrder, store, cache, connectivity),
    act: (cubit) => cubit.loadHistory(),
    expect: () => [
      isA<HistoryLoading>(),
      isA<HistorySuccess>().having((s) => s.cachedAt, 'cachedAt', isNull),
    ],
    tearDown: () => connectivity.close(),
  );

  blocTest<HistoryCubit, HistoryState>(
    'loadHistory while offline with a warm cache sets cachedAt to the cache timestamp',
    setUp: () async {
      connectivity = ConnectivityCubit(
        initial: ConnectivityResult.none,
        stream: const Stream.empty(),
      );
      await cache.save(OrderRepositoryImpl.historyCacheKey, {});
      when(
        () => listOrders.call(page: 1, limit: 20),
      ).thenAnswer((_) async => Success([_summary(1)]));
    },
    build: () =>
        HistoryCubit(listOrders, cancelOrder, store, cache, connectivity),
    act: (cubit) => cubit.loadHistory(),
    expect: () => [
      isA<HistoryLoading>(),
      isA<HistorySuccess>().having((s) => s.cachedAt, 'cachedAt', isNotNull),
    ],
    tearDown: () => connectivity.close(),
  );

  blocTest<HistoryCubit, HistoryState>(
    'loadMore while offline is a no-op',
    setUp: () {
      connectivity = ConnectivityCubit(
        initial: ConnectivityResult.none,
        stream: const Stream.empty(),
      );
    },
    build: () =>
        HistoryCubit(listOrders, cancelOrder, store, cache, connectivity),
    seed: () => HistorySuccess([_summary(1).toHistoryOrder()], hasMore: true),
    act: (cubit) => cubit.loadMore(),
    expect: () => [],
    verify: (_) => verifyNever(
      () => listOrders.call(
        page: any(named: 'page'),
        limit: any(named: 'limit'),
      ),
    ),
    tearDown: () => connectivity.close(),
  );

  group('first-page lifecycle', () {
    late Completer<Result<List<RemoteOrderSummary>>> request;

    setUp(() {
      connectivity = ConnectivityCubit(
        initial: ConnectivityResult.wifi,
        stream: const Stream.empty(),
      );
      request = Completer<Result<List<RemoteOrderSummary>>>();
      when(
        () => listOrders.call(page: 1, limit: 20),
      ).thenAnswer((_) => request.future);
    });

    tearDown(() => connectivity.close());

    final loaded = HistorySuccess(
      [_summary(1).toHistoryOrder()],
      hasMore: true,
      cachedAt: DateTime.utc(2026, 9, 1),
    );
    for (final (description, initial, result)
        in <(String, HistoryState, Result<List<RemoteOrderSummary>>)>[
          ('loaded to success', loaded, Success([_summary(2)])),
          ('loaded to error', loaded, const Failure('refresh failed')),
          (
            'empty to success',
            const HistorySuccess([]),
            Success([_summary(2)]),
          ),
          (
            'error to empty',
            const HistoryError('old error'),
            const Success([]),
          ),
        ]) {
      blocTest<HistoryCubit, HistoryState>(
        'refresh retains $description until completion and blocks pagination',
        build: () =>
            HistoryCubit(listOrders, cancelOrder, store, cache, connectivity),
        seed: () => initial,
        act: (cubit) async {
          var completed = false;
          final refresh = cubit
              .loadHistory(refresh: true)
              .then((_) => completed = true);
          await cubit.loadMore();

          expect(cubit.state, same(initial));
          expect(completed, isFalse);
          verifyNever(() => listOrders.call(page: 2, limit: 20));

          request.complete(result);
          await refresh;
          expect(completed, isTrue);
        },
        expect: () => [
          switch (result) {
            Success(data: final summaries) => HistorySuccess(
              summaries
                  .map((s) => s.toHistoryOrder().copyWith(details: null))
                  .toList(),
            ),
            Failure(message: final message) => HistoryError(message),
          },
        ],
        verify: (_) =>
            verify(() => listOrders.call(page: 1, limit: 20)).called(1),
      );
    }

    blocTest<HistoryCubit, HistoryState>(
      'initial refresh shows loading, coalesces first-page calls, and allows retry',
      build: () =>
          HistoryCubit(listOrders, cancelOrder, store, cache, connectivity),
      act: (cubit) async {
        final first = cubit.loadHistory(refresh: true);
        final duplicate = cubit.loadHistory();
        expect(duplicate, same(first));
        expect(cubit.state, isA<HistoryLoading>());
        await cubit.loadMore();
        verify(() => listOrders.call(page: 1, limit: 20)).called(1);
        verifyNever(() => listOrders.call(page: 2, limit: 20));

        request.complete(const Failure('first request failed'));
        await Future.wait([first, duplicate]);

        request = Completer<Result<List<RemoteOrderSummary>>>();
        final retry = cubit.loadHistory();
        expect(retry, isNot(same(first)));
        expect(cubit.loadHistory(refresh: true), same(retry));
        request.complete(Success([_summary(2)]));
        await retry;
      },
      expect: () => [
        HistoryLoading(),
        const HistoryError('first request failed'),
        HistoryLoading(),
        HistorySuccess([_summary(2).toHistoryOrder().copyWith(details: null)]),
      ],
      verify: (_) =>
          verify(() => listOrders.call(page: 1, limit: 20)).called(1),
    );

    for (final staleResult in <Result<List<RemoteOrderSummary>>>[
      Success([_summary(21)]),
      const Failure('stale page failed'),
    ]) {
      final fresh = List.generate(20, (index) => _summary(101 + index));
      final freshState = HistorySuccess(
        fresh.map((s) => s.toHistoryOrder().copyWith(details: null)).toList(),
        hasMore: true,
      );
      blocTest<HistoryCubit, HistoryState>(
        'refresh ignores stale pagination ${staleResult.runtimeType} and resets page',
        build: () =>
            HistoryCubit(listOrders, cancelOrder, store, cache, connectivity),
        seed: () => loaded,
        act: (cubit) async {
          final page = Completer<Result<List<RemoteOrderSummary>>>();
          when(
            () => listOrders.call(page: 2, limit: 20),
          ).thenAnswer((_) => page.future);
          final pagination = cubit.loadMore();
          expect((cubit.state as HistorySuccess).isLoadingMore, isTrue);

          final refresh = cubit.loadHistory(refresh: true);
          expect(cubit.state, loaded);
          await cubit.loadMore();
          verify(() => listOrders.call(page: 2, limit: 20)).called(1);

          request.complete(Success(fresh));
          await refresh;
          final refreshed = cubit.state;
          expect(refreshed, freshState);

          page.complete(staleResult);
          await pagination;
          expect(cubit.state, same(refreshed));

          when(
            () => listOrders.call(page: 2, limit: 20),
          ).thenAnswer((_) async => Success([_summary(121)]));
          await cubit.loadMore();
          verify(() => listOrders.call(page: 2, limit: 20)).called(1);
          verifyNever(() => listOrders.call(page: 3, limit: 20));
        },
        expect: () => [
          loaded.copyWith(isLoadingMore: true),
          loaded,
          freshState,
          freshState.copyWith(isLoadingMore: true),
          HistorySuccess([
            ...freshState.orders,
            _summary(121).toHistoryOrder().copyWith(details: null),
          ]),
        ],
      );
    }

    for (final pagination in [false, true]) {
      blocTest<HistoryCubit, HistoryState>(
        'close ignores pending ${pagination ? 'pagination' : 'first-page'} response',
        build: () =>
            HistoryCubit(listOrders, cancelOrder, store, cache, connectivity),
        seed: () => loaded,
        act: (cubit) async {
          when(
            () => listOrders.call(page: 2, limit: 20),
          ).thenAnswer((_) => request.future);
          final pending = pagination
              ? cubit.loadMore()
              : cubit.loadHistory(refresh: true);
          final beforeClose = cubit.state;
          await cubit.close();

          request.complete(Success([_summary(2)]));
          await expectLater(pending, completes);
          expect(cubit.state, same(beforeClose));

          await cubit.loadHistory(refresh: true);
          await cubit.loadMore();
          verify(
            () => listOrders.call(page: pagination ? 2 : 1, limit: 20),
          ).called(1);
          verifyNoMoreInteractions(listOrders);
        },
        expect: () => [if (pagination) loaded.copyWith(isLoadingMore: true)],
      );
    }
  });
}
