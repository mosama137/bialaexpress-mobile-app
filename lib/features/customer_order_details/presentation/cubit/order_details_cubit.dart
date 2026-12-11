import 'package:collection/collection.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/cache/cache_store.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/network/connectivity_cubit.dart';
import '../../../../core/network/result.dart';
import '../../../customer_history/data/orders_history_store.dart';
import '../../../customer_history/data/repositories/order_repository_impl.dart';
import '../../../customer_history/domain/usecases/cancel_order_usecase.dart';
import '../../../customer_history/domain/usecases/list_orders_usecase.dart';
import 'order_details_state.dart';

@injectable
class OrderDetailsCubit extends Cubit<OrderDetailsState> {
  final OrdersHistoryStore _store;
  final ListOrdersUseCase _listOrdersUseCase;
  final CacheStore _cache;
  final ConnectivityCubit _connectivity;
  final CancelOrderUseCase? _cancelOrderUseCase;
  int _generation = 0;

  OrderDetailsCubit(
    this._store,
    this._listOrdersUseCase,
    this._cache,
    this._connectivity, {
    CancelOrderUseCase? cancelOrderUseCase,
  }) : _cancelOrderUseCase = cancelOrderUseCase,
       super(OrderDetailsInitial());

  Future<void> loadOrderDetails(String id) async {
    final generation = ++_generation;
    emit(OrderDetailsLoading());

    final orderId = int.tryParse(id);
    final cached = orderId != null ? _store.detailFor(orderId) : null;

    // No single-order endpoint exists. Walk the existing pages until found,
    // stopping offline or at a bounded page cap to avoid rate-limit storms.
    const maxSearchPages = 10;
    var page = 1;
    var result = await _listOrdersUseCase.call(page: page, limit: 20);
    while (page < maxSearchPages) {
      if (isClosed || generation != _generation) return;
      if (result case Success(data: final rows, cachedAt: final resultCachedAt)) {
        if (_connectivity.isOffline ||
            resultCachedAt != null ||
            rows.length < 20 ||
            rows.any((s) => s.id.toString() == id)) {
          break;
        }
      } else {
        break;
      }
      result = await _listOrdersUseCase.call(page: ++page, limit: 20);
    }
    if (isClosed || generation != _generation) return;
    switch (result) {
      case Success(data: final summaries, cachedAt: final resultCachedAt):
        final match = summaries.where((s) => s.id.toString() == id).firstOrNull;
        final isOfflineOrCached =
            _connectivity.isOffline || resultCachedAt != null;
        final cachedAt =
            resultCachedAt ??
            (_connectivity.isOffline
                ? await _cache.cachedAt(OrderRepositoryImpl.historyCacheKey)
                : null);
        if (isClosed || generation != _generation) return;
        if (isOfflineOrCached && cached != null) {
          emit(OrderDetailsSuccess(cached, isLocalSnapshot: true));
          return;
        }
        if (match != null) {
          // The list endpoint now returns full detail (shop/item breakdown,
          // route, per-shop collection status) inline — prefer that. Local
          // session cache is only a fallback for orders the backend doesn't
          // return detail for.
          final fresh = _store.preserveLocalProductImages(
            match.toHistoryOrder(),
          );
          emit(
            OrderDetailsSuccess(
              fresh.details != null
                  ? fresh
                  : fresh.copyWith(details: cached?.details),
              cachedAt: cachedAt,
            ),
          );
        } else if (cached != null && isOfflineOrCached) {
          emit(OrderDetailsSuccess(cached, isLocalSnapshot: true));
        } else {
          emit(const OrderDetailsError('لم يتم العثور على الطلب'));
        }
      case Failure(message: final message):
        if (cached != null) {
          emit(OrderDetailsSuccess(cached, isLocalSnapshot: true));
        } else {
          emit(OrderDetailsError(message));
        }
    }
  }

  /// Cancels a pending order live; returns `null` on success or an Arabic error.
  Future<String?> cancelOrder(String id) async {
    final current = state;
    if (current is! OrderDetailsSuccess || current.isCancelling) return null;
    if (_connectivity.isOffline) return 'لا يوجد اتصال بالإنترنت';

    final parsedOrderId = int.tryParse(id);
    if (parsedOrderId == null) return 'رقم الطلب غير صالح';

    final useCase =
        _cancelOrderUseCase ??
        (getIt.isRegistered<CancelOrderUseCase>()
            ? getIt<CancelOrderUseCase>()
            : null);
    if (useCase == null) return 'تعذر إلغاء الطلب حالياً';

    emit(current.copyWith(isCancelling: true));
    final result = await useCase.call(parsedOrderId);
    if (isClosed) return null;

    switch (result) {
      case Success():
        // Notify HistoryCubit and HomeCubit so lists reflect the cancellation.
        _store.notifyOrdersChanged();
        await loadOrderDetails(id);
        return null;
      case Failure(message: final message):
        await loadOrderDetails(id);
        return message;
    }
  }
}
