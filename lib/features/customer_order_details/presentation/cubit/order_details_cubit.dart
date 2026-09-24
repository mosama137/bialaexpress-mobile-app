import 'package:collection/collection.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/cache/cache_store.dart';
import '../../../../core/network/connectivity_cubit.dart';
import '../../../../core/network/result.dart';
import '../../../customer_history/data/orders_history_store.dart';
import '../../../customer_history/data/repositories/order_repository_impl.dart';
import '../../../customer_history/domain/usecases/list_orders_usecase.dart';
import 'order_details_state.dart';

@injectable
class OrderDetailsCubit extends Cubit<OrderDetailsState> {
  final OrdersHistoryStore _store;
  final ListOrdersUseCase _listOrdersUseCase;
  final CacheStore _cache;
  final ConnectivityCubit _connectivity;

  OrderDetailsCubit(
    this._store,
    this._listOrdersUseCase,
    this._cache,
    this._connectivity,
  ) : super(OrderDetailsInitial());

  Future<void> loadOrderDetails(String id) async {
    emit(OrderDetailsLoading());

    final orderId = int.tryParse(id);
    final cached = orderId != null ? _store.detailFor(orderId) : null;

    // Status/isActive must always come from the backend — the local session
    // cache is only a placeholder written at creation time (status hardcoded
    // to "pending") and never updated afterwards, so trusting it here shows
    // a stale status that drifts from what history/home display.
    // No single-order backend endpoint exists, so fall back to the first
    // history page only — matches the history screen's own page size instead
    // of over-fetching. That same call transparently returns offline-cached
    // data when offline (see OrderRepositoryImpl.listOrders).
    // ponytail: only finds orders within the most recent page; add a
    // GET /order/client/:id endpoint if deep links to older orders matter.
    final result = await _listOrdersUseCase.call(page: 1, limit: 20);
    switch (result) {
      case Success(data: final summaries):
        final match = summaries.where((s) => s.id.toString() == id).firstOrNull;
        final cachedAt = _connectivity.isOffline
            ? await _cache.cachedAt(OrderRepositoryImpl.historyCacheKey)
            : null;
        if (match != null) {
          // The list endpoint now returns full detail (shop/item breakdown,
          // route, per-shop collection status) inline — prefer that. Local
          // session cache is only a fallback for orders the backend doesn't
          // return detail for.
          final fresh = match.toHistoryOrder();
          emit(OrderDetailsSuccess(
            fresh.details != null ? fresh : fresh.copyWith(details: cached?.details),
            cachedAt: cachedAt,
          ));
        } else if (cached != null) {
          // Older order outside the fetched page — better to show the stale
          // cached snapshot than nothing.
          emit(OrderDetailsSuccess(cached, cachedAt: cachedAt));
        } else {
          emit(const OrderDetailsError('لم يتم العثور على الطلب'));
        }
      case Failure(message: final message):
        if (cached != null) {
          emit(OrderDetailsSuccess(cached));
        } else {
          emit(OrderDetailsError(message));
        }
    }
  }
}
