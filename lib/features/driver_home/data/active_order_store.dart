import 'dart:convert';

import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/entities/captain_order_entity.dart';
import 'models/captain_order_model.dart';

/// Persists the order this captain has accepted.
/// Restored snapshots are reconciled with GET /order/captain.
@lazySingleton
class ActiveOrderStore {
  final SharedPreferences _prefs;
  ActiveOrderStore(this._prefs);
  Future<void>? _pendingWrite;

  // Logout cleanup and new-session saves must follow any already-started write.
  Future<void> _write(Future<void> Function() action) {
    final result = _pendingWrite?.then((_) => action()) ?? action();
    late final Future<void> queued;
    queued = result.catchError((Object _) {}).whenComplete(() {
      if (identical(_pendingWrite, queued)) _pendingWrite = null;
    });
    _pendingWrite = queued;
    return result;
  }

  static const _activeOrderKey = 'captain_active_order';
  static const _activeOrdersKey = 'captain_active_orders';
  static const _completedOrdersKey = 'captain_completed_orders';
  static const _isAvailableKey = 'captain_is_available';

  CaptainOrderEntity? read() =>
      readAll().firstOrNull ?? _decodeOne(_prefs.getString(_activeOrderKey));

  List<CaptainOrderEntity> readAll() {
    final raw = _prefs.getString(_activeOrdersKey);
    if (raw != null) {
      try {
        final decoded = jsonDecode(raw);
        if (decoded is List) {
          final parsed = <CaptainOrderEntity>[];
          for (final item in decoded.whereType<Map<String, dynamic>>()) {
            try {
              parsed.add(CaptainOrderModel.fromJson(item).toEntity());
            } catch (_) {}
          }
          return parsed;
        }
      } catch (_) {}
    }
    final legacy = _decodeOne(_prefs.getString(_activeOrderKey));
    return legacy != null ? [legacy] : const [];
  }

  /// Last confirmed value only. Startup must reconcile via GET /captain/status.
  bool readIsAvailable() => _prefs.getBool(_isAvailableKey) ?? false;

  Future<void> saveIsAvailable(bool isAvailable) =>
      _prefs.setBool(_isAvailableKey, isAvailable);

  Future<void> save(
    CaptainOrderEntity order, {
    bool Function()? isCurrentSession,
  }) => _write(() async {
    if (isCurrentSession != null && !isCurrentSession()) return;
    final current = readAll();
    final updated = <CaptainOrderEntity>[];
    var replaced = false;
    for (final existing in current) {
      if (existing.id == order.id) {
        updated.add(order);
        replaced = true;
      } else {
        updated.add(existing);
      }
    }
    if (!replaced) updated.add(order);
    await _persistActiveList(updated);
  });

  Future<void> saveAll(
    List<CaptainOrderEntity> orders, {
    bool Function()? isCurrentSession,
  }) => _write(() async {
    if (isCurrentSession != null && !isCurrentSession()) return;
    await _persistActiveList(orders);
  });

  Future<void> removeActive(
    int orderId, {
    bool Function()? isCurrentSession,
  }) => _write(() async {
    if (isCurrentSession != null && !isCurrentSession()) return;
    final remaining = readAll().where((o) => o.id != orderId).toList();
    await _persistActiveList(remaining);
  });

  Future<void> _persistActiveList(List<CaptainOrderEntity> orders) async {
    if (orders.isEmpty) {
      await _prefs.remove(_activeOrdersKey);
      if (!await _prefs.remove(_activeOrderKey)) {
        throw StateError('Unable to clear active order');
      }
      return;
    }
    if (!await _prefs.setString(
      _activeOrdersKey,
      jsonEncode(orders.map(_encode).toList()),
    )) {
      throw StateError('Unable to persist active orders');
    }
    if (!await _prefs.setString(
      _activeOrderKey,
      jsonEncode(_encode(orders.first)),
    )) {
      throw StateError('Unable to persist active order');
    }
  }

  /// Moves the active snapshot into local history after server confirmation.
  Future<void> complete({
    CaptainOrderEntity? order,
    required bool Function() isCurrentSession,
  }) => _write(() async {
    if (!isCurrentSession()) return;
    final active = order ?? read();
    if (active == null) return;
    final completed = {
      for (final saved in readCompleted()) saved.id: saved,
      active.id: active,
    };
    const maxCompletedOrders = 100;
    final bounded = completed.values.toList()
      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
    final trimmed = bounded.length > maxCompletedOrders
        ? bounded.sublist(0, maxCompletedOrders)
        : bounded;
    if (!await _prefs.setString(
      _completedOrdersKey,
      jsonEncode(trimmed.map(_encode).toList()),
    )) {
      throw StateError('Unable to persist completed order');
    }
    // A new session may have saved its own active order during the write.
    if (!isCurrentSession()) return;
    final remaining = readAll().where((o) => o.id != active.id).toList();
    await _persistActiveList(remaining);
  });

  List<CaptainOrderEntity> readCompleted() {
    final raw = _prefs.getString(_completedOrdersKey);
    if (raw == null) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map((json) => CaptainOrderModel.fromJson(json).toEntity())
          .toList();
    } catch (_) {
      return [];
    }
  }

  /// Drops only the active order — used when the admin cancels/reassigns it
  /// out from under the captain. Unlike [clear], keeps completed history and
  /// lets the caller decide the new availability toggle explicitly.
  Future<void> clearActive() => _write(() async {
    await _prefs.remove(_activeOrdersKey);
    await _prefs.remove(_activeOrderKey);
  });

  /// Also drops the persisted availability toggle — logging out must not
  /// carry a previous "available" state into the next login.
  Future<void> clear() => _write(() async {
    await _prefs.remove(_activeOrdersKey);
    await _prefs.remove(_activeOrderKey);
    await _prefs.remove(_completedOrdersKey);
    await _prefs.remove(_isAvailableKey);
  });

  Map<String, dynamic> _encode(CaptainOrderEntity order) => CaptainOrderModel(
    id: order.id,
    formattedOrderId: order.formattedOrderId,
    type: order.type == CaptainOrderType.shipping ? 'SHIPPING' : 'SHOPPING',
    status: order.status,
    deliveryCost: order.deliveryCost,
    collectedPrice: order.collectedPrice,
    address: order.address,
    serviceAreaId: order.serviceAreaId,
    serviceAreaName: order.serviceAreaName,
    from: order.from,
    to: order.to,
    receiverPhone: order.receiverPhone,
    receiverName: order.receiverName,
    notes: order.notes,
    createdAt: order.createdAt,
    shoppingDetails: order.shoppingDetails,
    shippingType: order.shippingType,
    shipmentType: order.shipmentType,
    senderName: order.senderName,
    senderPhone: order.senderPhone,
    senderAddress: order.senderAddress,
    vehicleType: order.vehicleType,
    workflow: order.workflow,
    shipments: order.shipments,
  ).toJson();

  /// Returns null rather than throwing on a payload this build can't parse —
  /// an order stored by an older version would otherwise crash the captain's
  /// home screen on every launch, with no way to clear it from inside the app.
  CaptainOrderEntity? _decodeOne(String? raw) {
    if (raw == null) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      return CaptainOrderModel.fromJson(decoded).toEntity();
    } catch (_) {
      return null;
    }
  }
}
