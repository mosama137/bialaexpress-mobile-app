import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/cache/cache_store.dart';
import '../../../../core/network/connectivity_cubit.dart';
import '../../../../core/network/map_dio_error.dart';
import '../../../../core/network/result.dart';
import '../../../../core/services/storage_service.dart';
import '../../../customer_order_details/domain/entities/shop_status_entry.dart';
import '../../domain/entities/remote_order_summary.dart';
import '../../domain/repositories/order_repository.dart';
import '../datasources/order_remote_datasource.dart';
import '../orders_history_store.dart';

@LazySingleton(as: OrderRepository)
class OrderRepositoryImpl implements OrderRepository {
  final OrderRemoteDataSource _remote;
  final CacheStore _cache;
  final ConnectivityCubit _connectivity;
  final OrdersHistoryStore _history;
  final StorageService _storage;
  int _readRevision = 0;
  final Map<int, int> _observedRevisions = {};
  final Map<String, int> _cacheRevisions = {};
  OrderRepositoryImpl(
    this._remote,
    this._cache,
    this._connectivity,
    this._history,
    this._storage,
  ) {
    addSessionInvalidationListener(_storage, _clearRevisionMaps);
  }

  void _clearRevisionMaps() {
    _observedRevisions.clear();
    _cacheRevisions.clear();
  }

  /// Public so OrderDetailsCubit's read path for the same underlying list
  /// uses the identical key instead of duplicating the string.
  static const historyCacheKey = 'history_orders';

  /// Includes [limit] whenever it differs from the default history page size
  /// (20) so small recent-activity reads (e.g. HomeCubit's `limit: 3`) never
  /// overwrite the full 20-order offline history snapshot.
  static String historyCacheKeyFor({String? status, int limit = 20}) {
    if (status == null && limit == 20) return historyCacheKey;
    return '${historyCacheKey}_${status ?? 'all'}_$limit';
  }

  /// The backend's `createOrder` wraps the whole insert in a DB transaction
  /// and rolls back on any thrown error, and it no longer blocks order
  /// creation on captain availability server-side — an unassigned order is
  /// simply saved with a null captain. Despite that, it still labels any
  /// unrelated transient 500 (e.g. a DB lock) with the leftover
  /// `UNAVAILABLE_CAPTAINS` error code from the old blocking behavior. Since
  /// the transaction guarantees nothing was committed on that error, one
  /// silent retry is safe and turns most of those transients into a
  /// successful order instead of a misleading "no captains" message. A 503
  /// with the same code is the genuine closed-reception signal from the
  /// order-reception guard; it is never retried so the full-screen message
  /// surfaces immediately.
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
      e is DioException &&
      e.response?.statusCode != 503 &&
      (e.response?.data is Map) &&
      (e.response!.data as Map)['error'] == 'UNAVAILABLE_CAPTAINS';

  @override
  Future<Result<List<RemoteOrderSummary>>> listOrders({
    int page = 1,
    int limit = 20,
    String? status,
  }) async {
    final session = _storage.sessionGeneration;
    final revision = ++_readRevision;
    final cacheKey = historyCacheKeyFor(status: status, limit: limit);
    try {
      final response = await _remote.listOrders(
        page: page,
        limit: limit,
        status: status,
      );
      if (!_storage.isCurrentSession(session)) {
        return const Failure('انتهت الجلسة');
      }
      final entities = response.orders.map((o) => o.toEntity()).toList();
      if (page == 1 && revision >= (_cacheRevisions[cacheKey] ?? 0)) {
        _cacheRevisions[cacheKey] = revision;
      }
      final observations = entities
          .where((order) => revision >= (_observedRevisions[order.id] ?? 0))
          .toList();
      for (final order in observations) {
        _observedRevisions[order.id] = revision;
      }
      try {
        await _history.upsertRemote(
          observations.map((order) => order.toHistoryOrder()),
          isCurrentSession: () => _storage.isCurrentSession(session),
        );
      } catch (_) {
        // A local disk failure does not turn a successful remote read into an
        // older offline response. The next observation retries persistence.
      }
      if (!_storage.isCurrentSession(session)) {
        return const Failure('انتهت الجلسة');
      }
      // Only page 1 is cached — it's the only page relevant to "show
      // something while offline" (pagination itself is blocked offline by
      // the cubit), and caching every page would otherwise let a later
      // page's fetch silently overwrite the full page-1 snapshot.
      if (page == 1 && _cacheRevisions[cacheKey] == revision) {
        try {
          await _cache.save(cacheKey, {
            'orders': entities.map((e) => e.toJson()).toList(),
          });
        } catch (_) {
          // The fresh remote observation still wins over an older cache.
        }
      }
      if (!_storage.isCurrentSession(session)) {
        return const Failure('انتهت الجلسة');
      }
      return Success(entities);
    } catch (e) {
      if (!_storage.isCurrentSession(session)) {
        return const Failure('انتهت الجلسة');
      }
      if (page == 1 && (_connectivity.isOffline || isNetworkTransportError(e))) {
        final cached =
            await _cache.read(cacheKey, (json) => json) ??
            (cacheKey == historyCacheKey
                ? null
                : await _cache.read(historyCacheKey, (json) => json));
        if (!_storage.isCurrentSession(session)) {
          return const Failure('انتهت الجلسة');
        }
        if (cached != null) {
          var orders = (cached.value['orders'] as List)
              .cast<Map<String, dynamic>>()
              .map(RemoteOrderSummary.fromJson)
              .where((order) => status == null || order.status == status)
              .toList();
          if (orders.length > limit) {
            orders = orders.take(limit).toList();
          }
          return Success(orders, cachedAt: cached.cachedAt);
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
  Future<Result<List<ShopStatusEntry>>> getShopStatus(
    int shoppingOrderId,
  ) async {
    try {
      return Success(await _remote.getShopStatus(shoppingOrderId));
    } catch (e) {
      return Failure(mapDioError(e));
    }
  }
}
