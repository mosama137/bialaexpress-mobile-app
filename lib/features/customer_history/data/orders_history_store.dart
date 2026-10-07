import 'dart:async';
import 'dart:convert';
import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../domain/entities/history_order.dart';

/// Persisted per-order snapshots, seeded at creation and replaced by successful
/// remote observations on any page. Offline fallback never writes observations.
@lazySingleton
class OrdersHistoryStore {
  final SharedPreferences _prefs;
  final Map<int, HistoryOrder> _detailById;
  final _controller = StreamController<void>.broadcast();
  Future<void>? _pendingWrite;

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
      _detailById[int.parse(order.orderId)] = order;
    }
    // Do not emit onOrderCreated: these observations are already a refresh.
    await _persist(isCurrentSession: isCurrentSession);
  }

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
    unawaited(_persist().catchError((Object _) {}));
    _controller.add(null);
  }
}
