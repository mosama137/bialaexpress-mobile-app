import 'dart:async';
import 'dart:convert';
import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/services/session_lifecycle_hooks.dart';
import '../../../../core/services/storage_service.dart';
import '../../customer_shop/presentation/cubit/shop_state.dart'
    show ShopItem, ShopPlace;
import '../domain/entities/history_order.dart';

/// Persisted per-order snapshots, seeded at creation and replaced by successful
/// remote observations on any page. Offline fallback never writes observations.
@lazySingleton
class OrdersHistoryStore implements OrdersChangeNotifier {
  static const int maxStoredOrders = 100;

  final SharedPreferences _prefs;
  final StorageService? _storage;
  final Map<int, HistoryOrder> _detailById;
  final _controller = StreamController<void>.broadcast();
  final _observedController = StreamController<void>.broadcast();
  Future<void>? _pendingWrite;

  static const _prefsKey = 'orders_history_detail';

  OrdersHistoryStore(this._prefs, [@ignoreParam StorageService? storage])
      : _detailById = _load(_prefs),
        _storage = storage ??
            (getIt.isRegistered<StorageService>() ? getIt<StorageService>() : null) {
    addSessionInvalidationListener(_storage, _clearInMemory);
  }

  void _clearInMemory() {
    _detailById.clear();
  }

  /// Rehydrates persisted snapshots from disk when returning to customer mode
  /// after an in-session role switch.
  void reloadFromDisk() {
    if (_detailById.isNotEmpty) return;
    _detailById.addAll(_load(_prefs));
    if (!_controller.isClosed) {
      _controller.add(null);
    }
  }

  /// Clears both in-memory snapshots and persisted disk history.
  Future<void> clear() async {
    _detailById.clear();
    await _prefs.remove(_prefsKey);
  }

  void _trimToCapacity() {
    if (_detailById.length <= maxStoredOrders) return;
    final entries = _detailById.entries.toList()
      ..sort((a, b) {
        if (a.value.isActive != b.value.isActive) {
          return a.value.isActive ? -1 : 1;
        }
        return b.key.compareTo(a.key);
      });
    final keepIds = entries.take(maxStoredOrders).map((e) => e.key).toSet();
    _detailById.removeWhere((id, _) => !keepIds.contains(id));
  }

  void dispose() {
    removeSessionInvalidationListener(_storage, _clearInMemory);
    _controller.close();
    _observedController.close();
  }

  /// Runs in this singleton's constructor, so anything it throws happens
  /// before the app can render — and would repeat on every launch, since the
  /// unreadable value stays in prefs. A payload written by an older build
  /// (renamed/removed HistoryOrder fields) is the realistic way that happens,
  /// so bad entries are skipped individually and the rest still load.
  static Map<int, HistoryOrder> _load(SharedPreferences prefs) {
    final raw = prefs.getString(_prefsKey);
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return {};
      final result = <int, HistoryOrder>{};
      for (final entry in decoded.entries) {
        final id = int.tryParse(entry.key);
        if (id == null) continue;
        try {
          result[id] = HistoryOrder.fromJson(
            entry.value as Map<String, dynamic>,
          );
        } catch (_) {
          // One unreadable order shouldn't cost the user the whole history.
        }
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  Future<void> _persist({bool Function()? isCurrentSession}) {
    Future<void> write() async {
      if (isCurrentSession != null && !isCurrentSession()) return;
      if (!await _prefs.setString(
        _prefsKey,
        jsonEncode(
          _detailById.map(
            (id, order) => MapEntry(id.toString(), order.toJson()),
          ),
        ),
      )) {
        throw StateError('Unable to persist order details');
      }
    }

    final result = _pendingWrite?.then((_) => write()) ?? write();
    late final Future<void> queued;
    queued = result.catchError((Object _) {}).whenComplete(() {
      if (identical(_pendingWrite, queued)) _pendingWrite = null;
    });
    _pendingWrite = queued;
    return result;
  }

  Future<void> upsertRemote(
    Iterable<HistoryOrder> orders, {
    required bool Function() isCurrentSession,
  }) async {
    if (!isCurrentSession()) return;
    for (final order in orders) {
      final parsedId = int.tryParse(order.orderId);
      if (parsedId == null) continue;
      _detailById[parsedId] = preserveLocalProductImages(order);
    }
    _trimToCapacity();
    // Do not emit onOrderCreated: these observations are already a refresh.
    await _persist(isCurrentSession: isCurrentSession);
    if (!_observedController.isClosed) {
      _observedController.add(null);
    }
  }

  /// Fires whenever a new order's detail is cached, or any order's status
  /// changes (e.g. cancelled), so `HistoryCubit`/`HomeCubit` (which live
  /// inside a `StatefulShellRoute` branch Flutter never disposes) know to
  /// reload the list even while their tab isn't the active branch.
  Stream<void> get onOrderCreated => _controller.stream;

  /// Fires after remote observations are persisted. Kept separate from
  /// [onOrderCreated] because the screens listening to that stream trigger the
  /// refresh that produced these observations, so emitting there would loop.
  Stream<void> get onOrdersObserved => _observedController.stream;

  /// Rebuilds [remote] with locally cached product images/category tags.
  /// The API does not return images, so callers that render a fresh response
  /// directly (rather than reading [detailFor]) must apply this too.
  HistoryOrder preserveLocalProductImages(HistoryOrder remote) {
    final localDetails =
        _detailById[int.tryParse(remote.orderId) ?? -1]?.details;
    final remoteDetails = remote.details;
    if (localDetails is! ShoppingOrderDetails ||
        remoteDetails is! ShoppingOrderDetails) {
      return remote;
    }

    final localPlaces = <String, ShopPlace>{};
    for (final place in localDetails.places) {
      localPlaces.putIfAbsent(place.name, () => place);
    }

    final places = remoteDetails.places.map((remotePlace) {
      final localPlace = localPlaces[remotePlace.name];
      if (localPlace == null) return remotePlace;

      final localItems = <String, ShopItem>{};
      for (final item in localPlace.items) {
        localItems.putIfAbsent('${item.name}\u0000${item.unit}', () => item);
      }

      final items = remotePlace.items.map((remoteItem) {
        final localItem =
            localItems['${remoteItem.name}\u0000${remoteItem.unit}'];
        final imageUrl = remoteItem.imgUrl ?? localItem?.imgUrl;
        final price = remoteItem.price ?? localItem?.price;
        final compareAtPrice =
            remoteItem.compareAtPrice ?? localItem?.compareAtPrice;
        final productId = remoteItem.productId ?? localItem?.productId;
        if (imageUrl == remoteItem.imgUrl &&
            price == remoteItem.price &&
            compareAtPrice == remoteItem.compareAtPrice &&
            productId == remoteItem.productId) {
          return remoteItem;
        }
        return remoteItem.copyWith(
          imgUrl: imageUrl,
          price: price,
          compareAtPrice: compareAtPrice,
          productId: productId,
        );
      }).toList();

      return ShopPlace(
        name: remotePlace.name,
        items: items,
        status: remotePlace.status,
        category: remotePlace.category ?? localPlace.category,
        paidAmount: remotePlace.paidAmount ?? localPlace.paidAmount,
        storeId: remotePlace.storeId ?? localPlace.storeId,
      );
    }).toList();

    return remote.copyWith(
      details: ShoppingOrderDetails(
        receiverName: remoteDetails.receiverName,
        receiverPhone: remoteDetails.receiverPhone,
        address: remoteDetails.address,
        places: places,
        captainName: remoteDetails.captainName,
        captainPhone: remoteDetails.captainPhone,
      ),
    );
  }

  HistoryOrder? detailFor(int orderId) => _detailById[orderId];

  /// Every locally persisted/observed order. Used by install-level signals
  /// (e.g. the rating prompt) that only need aggregate status counts.
  Iterable<HistoryOrder> get orders => _detailById.values;

  /// Call after any action that changes an order's status server-side
  /// (e.g. cancel) so every listening screen re-fetches, not just the one
  /// that triggered the action.
  void notifyOrdersChanged() => _controller.add(null);

  void addOrder({
    required int orderId,
    required OrderType type,
    required double totalPrice,
    required Object details,
  }) {
    // A delayed creation reply must not replace an already-observed order,
    // including one restored from disk after restart.
    if (_detailById.containsKey(orderId)) return;
    _detailById[orderId] = HistoryOrder(
      orderId: orderId.toString(),
      type: type,
      status: 'قيد الإنتظار',
      date: 'الآن',
      totalPrice: totalPrice,
      isActive: true,
      canCancel: true,
      details: details,
    );
    _trimToCapacity();
    unawaited(_persist().catchError((Object _) {}));
    if (!_controller.isClosed) {
      _controller.add(null);
    }
  }
}
