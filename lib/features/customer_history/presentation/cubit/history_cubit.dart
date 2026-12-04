import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/cache/cache_store.dart';
import '../../../../core/network/connectivity_cubit.dart';
import '../../../../core/network/result.dart';
import '../../data/orders_history_store.dart';
import '../../data/repositories/order_repository_impl.dart';
import '../../domain/usecases/cancel_order_usecase.dart';
import '../../domain/usecases/list_orders_usecase.dart';
import 'history_state.dart';

const _pageLimit = 20;

@injectable
class HistoryCubit extends Cubit<HistoryState> {
  final ListOrdersUseCase _listOrdersUseCase;
  final CancelOrderUseCase _cancelOrderUseCase;
  final OrdersHistoryStore _store;
  final CacheStore _cache;
  final ConnectivityCubit _connectivity;
  late final StreamSubscription<void> _sub;

  int _page = 1;
  int _loadGeneration = 0;
  Future<void>? _historyLoad;
  String? _selectedStatus;

  String? get selectedStatus => _selectedStatus;

  HistoryCubit(
    this._listOrdersUseCase,
    this._cancelOrderUseCase,
    this._store,
    this._cache,
    this._connectivity,
  ) : super(HistoryInitial()) {
    _sub = _store.onOrderCreated.listen((_) => loadHistory());
  }

  /// Loads (or reloads, e.g. on pull-to-refresh) the first page.
  Future<void> loadHistory({bool refresh = false}) {
    if (isClosed) return Future.value();
    if (_historyLoad != null) return _historyLoad!;
    final generation = ++_loadGeneration;
    return _historyLoad = _loadHistory(refresh: refresh, generation: generation)
        .whenComplete(() {
          if (generation == _loadGeneration) _historyLoad = null;
        });
  }

  Future<void> selectStatus(String? status) {
    if (isClosed || status == _selectedStatus) return Future.value();
    _selectedStatus = status;
    // A new filter supersedes both first-page and pagination requests.
    _historyLoad = null;
    return loadHistory();
  }

  Future<void> _loadHistory({
    required bool refresh,
    required int generation,
  }) async {
    final status = _selectedStatus;
    final current = state;
    if (!refresh || current is HistoryInitial) {
      emit(HistoryLoading());
    } else if (current is HistorySuccess && current.isLoadingMore) {
      emit(current.copyWith(isLoadingMore: false));
    }
    _page = 1;
    final result = await _listOrdersUseCase.call(
      page: _page,
      limit: _pageLimit,
      status: status,
    );
    if (isClosed || generation != _loadGeneration) return;
    switch (result) {
      case Success(data: final summaries, cachedAt: final resultCachedAt):
        final orders = summaries.map((s) {
          final order = s.toHistoryOrder();
          return order.details != null
              ? order
              : order.copyWith(details: _store.detailFor(s.id)?.details);
        }).toList();
        // A page-1 Success while offline (or on a network transport fallback)
        // came from the repository's cache — surface when it was cached so the
        // UI can flag it instead of presenting stale data as fresh.
        final cachedAt =
            resultCachedAt ??
            (_connectivity.isOffline
                ? await _cache.cachedAt(
                        OrderRepositoryImpl.historyCacheKeyFor(
                          status: status,
                          limit: _pageLimit,
                        ),
                      ) ??
                      await _cache.cachedAt(OrderRepositoryImpl.historyCacheKey)
                : null);
        if (isClosed || generation != _loadGeneration) return;
        emit(
          HistorySuccess(
            orders,
            hasMore: summaries.length == _pageLimit,
            cachedAt: cachedAt,
          ),
        );
      case Failure(message: final message):
        emit(HistoryError(message));
    }
  }

  /// Fetches the next page and appends it, for infinite scroll. Blocked
  /// offline — only page 1 is cached (see Task 7), so there is nothing to
  /// serve for a further page without a live request.
  Future<void> loadMore() async {
    if (isClosed || _historyLoad != null) return;
    final current = state;
    if (current is! HistorySuccess ||
        !current.hasMore ||
        current.isLoadingMore) {
      return;
    }
    if (_connectivity.isOffline) return;

    emit(current.copyWith(isLoadingMore: true));
    final generation = _loadGeneration;
    final nextPage = _page + 1;
    final result = await _listOrdersUseCase.call(
      page: nextPage,
      limit: _pageLimit,
      status: _selectedStatus,
    );
    // A first-page refresh supersedes any page that was already in flight.
    if (isClosed || generation != _loadGeneration) return;
    switch (result) {
      case Success(data: final summaries):
        _page = nextPage;
        final newOrders = summaries.map((s) {
          final order = s.toHistoryOrder();
          return order.details != null
              ? order
              : order.copyWith(details: _store.detailFor(s.id)?.details);
        }).toList();
        emit(
          HistorySuccess(
            [...current.orders, ...newOrders],
            hasMore: summaries.length == _pageLimit,
            isLoadingMore: false,
          ),
        );
      case Failure():
        emit(current.copyWith(isLoadingMore: false));
    }
  }

  /// Blocked offline — cancelling is a write the backend must apply live,
  /// not something a cached snapshot can reflect.
  Future<void> cancelOrder(String orderId) async {
    if (_connectivity.isOffline) {
      final current = state;
      if (current is HistorySuccess) {
        emit(current.copyWith(snackbarMessage: 'لا يوجد اتصال بالإنترنت'));
      }
      return;
    }

    final parsedOrderId = int.tryParse(orderId);
    if (parsedOrderId == null) return;
    final result = await _cancelOrderUseCase.call(parsedOrderId);
    if (isClosed) return;
    switch (result) {
      case Success():
        // Notifies HomeCubit too (same stream) — otherwise its "recent
        // activity" list keeps showing the pre-cancel status, since it
        // only reloads on new-order-created, not on other status changes.
        _store.notifyOrdersChanged();
      case Failure(message: final message):
        // A cancel can fail because the order already moved past a
        // cancellable state (e.g. a captain accepted it moments earlier) —
        // don't wipe the whole list with a full error screen for that.
        // Show it as a snackbar and reload so the list reflects reality.
        final current = state;
        if (current is HistorySuccess) {
          emit(current.copyWith(snackbarMessage: message));
        }
        await loadHistory();
    }
  }

  @override
  Future<void> close() {
    _sub.cancel();
    return super.close();
  }
}
