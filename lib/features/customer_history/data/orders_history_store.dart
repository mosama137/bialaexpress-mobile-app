import 'dart:async';
import 'dart:convert';
import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../domain/entities/history_order.dart';

/// Persisted cache of full order detail (e.g. shopping cart items), keyed by
/// the real backend `orderId`. Populated the moment an order is created; NOT
/// the list source of truth — `HistoryCubit`/`HomeCubit` load the list from
/// `OrderRepository.listOrders()` (Task 6) and merge in this cache's detail
/// when present.
///
/// Backed by SharedPreferences (not just in-memory) so this detail survives
/// an app restart — the backend has no endpoint to re-fetch full item-level
/// detail for an existing order, so once this is gone it's gone for good.
@lazySingleton
class OrdersHistoryStore {
  final SharedPreferences _prefs;
  final Map<int, HistoryOrder> _detailById;
  final _controller = StreamController<void>.broadcast();

  static const _prefsKey = 'orders_history_detail';

  OrdersHistoryStore(this._prefs) : _detailById = _load(_prefs);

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
          result[id] = HistoryOrder.fromJson(entry.value as Map<String, dynamic>);
        } catch (_) {
          // One unreadable order shouldn't cost the user the whole history.
        }
      }
      return result;
    } catch (_) {
      return {};
    }
  }

  Future<void> _persist() => _prefs.setString(
        _prefsKey,
        jsonEncode(_detailById.map((id, order) => MapEntry(id.toString(), order.toJson()))),
      );

  /// Fires whenever a new order's detail is cached, or any order's status
  /// changes (e.g. cancelled), so `HistoryCubit`/`HomeCubit` (which live
  /// inside a `StatefulShellRoute` branch Flutter never disposes) know to
  /// reload the list even while their tab isn't the active branch.
  Stream<void> get onOrderCreated => _controller.stream;

  HistoryOrder? detailFor(int orderId) => _detailById[orderId];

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
    unawaited(_persist());
    _controller.add(null);
  }
}
