import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/cache/cache_store.dart';
import '../../../../core/network/connectivity_cubit.dart';
import '../../../../core/network/map_dio_error.dart';
import '../../../../core/network/result.dart';
import '../../../customer_order_details/domain/entities/shop_status_entry.dart';
import '../../domain/entities/remote_order_summary.dart';
import '../../domain/repositories/order_repository.dart';
import '../datasources/order_remote_datasource.dart';

@LazySingleton(as: OrderRepository)
class OrderRepositoryImpl implements OrderRepository {
  final OrderRemoteDataSource _remote;
  final CacheStore _cache;
  final ConnectivityCubit _connectivity;
  OrderRepositoryImpl(this._remote, this._cache, this._connectivity);

  /// Public so OrderDetailsCubit's read path for the same underlying list
  /// uses the identical key instead of duplicating the string.
  static const historyCacheKey = 'history_orders';

  /// The backend's `createOrder` wraps the whole insert in a DB transaction
  /// and rolls back on any thrown error, and it no longer blocks order
  /// creation on captain availability server-side — an unassigned order is
  /// simply saved with a null captain. Despite that, it still labels any
  /// unrelated transient 500 (e.g. a DB lock) with the leftover
  /// `UNAVAILABLE_CAPTAINS` error code from the old blocking behavior. Since
  /// the transaction guarantees nothing was committed on that error, one
  /// silent retry is safe and turns most of those transients into a
  /// successful order instead of a misleading "no captains" message.
  @override
  Future<Result<int>> createOrder(Map<String, dynamic> body) async {
    try {
      return Success(await _remote.createOrder(body));
    } catch (e) {
      if (_isStaleUnavailableCaptainsError(e)) {
        try {
          return Success(await _remote.createOrder(body));
        } catch (retryError) {
          return Failure(mapDioError(retryError));
        }
      }
      return Failure(mapDioError(e));
    }
  }

  bool _isStaleUnavailableCaptainsError(Object e) =>
      e is DioException && (e.response?.data is Map) && (e.response!.data as Map)['error'] == 'UNAVAILABLE_CAPTAINS';

  @override
  Future<Result<List<RemoteOrderSummary>>> listOrders({int page = 1, int limit = 20}) async {
    try {
      final response = await _remote.listOrders(page: page, limit: limit);
      final entities = response.orders.map((o) => o.toEntity()).toList();
      // Only page 1 is cached — it's the only page relevant to "show
      // something while offline" (pagination itself is blocked offline by
      // the cubit), and caching every page would otherwise let a later
      // page's fetch silently overwrite the full page-1 snapshot.
      if (page == 1) {
        await _cache.save(historyCacheKey, {'orders': entities.map((e) => e.toJson()).toList()});
      }
      return Success(entities);
    } catch (e) {
      if (page == 1 && _connectivity.isOffline) {
        final cached = await _cache.read(historyCacheKey, (json) => json);
        if (cached != null) {
          final orders = (cached.value['orders'] as List)
              .cast<Map<String, dynamic>>()
              .map(RemoteOrderSummary.fromJson)
              .toList();
          return Success(orders);
        }
      }
      return Failure(mapDioError(e));
    }
  }

  @override
  Future<Result<void>> cancelOrder(int orderId) async {
    try {
      await _remote.cancelOrder(orderId);
      return const Success(null);
    } catch (e) {
      return Failure(mapDioError(e));
    }
  }

  @override
  Future<Result<int?>> checkPromoCode(String promoCode) async {
    try {
      return Success(await _remote.checkPromoCode(promoCode));
    } catch (e) {
      return Failure(mapDioError(e));
    }
  }

  @override
  Future<Result<List<ShopStatusEntry>>> getShopStatus(int shoppingOrderId) async {
    try {
      return Success(await _remote.getShopStatus(shoppingOrderId));
    } catch (e) {
      return Failure(mapDioError(e));
    }
  }
}
