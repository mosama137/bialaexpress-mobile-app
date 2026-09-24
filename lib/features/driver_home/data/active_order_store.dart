import 'dart:convert';

import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../domain/entities/captain_order_entity.dart';
import 'models/captain_order_model.dart';

/// Persists the order this captain has accepted.
///
/// ponytail: the backend has no endpoint to re-fetch a captain's in-progress
/// order (`GET /captain/order` only ever returns *available* work), so the
/// accepted order is cached locally to survive an app restart. Drop this store
/// once the backend exposes a "my current order" endpoint.
@lazySingleton
class ActiveOrderStore {
  final SharedPreferences _prefs;
  ActiveOrderStore(this._prefs);

  static const _activeOrderKey = 'captain_active_order';
  static const _completedOrdersKey = 'captain_completed_orders';
  static const _isAvailableKey = 'captain_is_available';

  CaptainOrderEntity? read() => _decodeOne(_prefs.getString(_activeOrderKey));

  /// Last toggle state the captain set. Backend has no GET for this either
  /// (only POST /captain/status to set it), so this is also the only source
  /// of truth for "what should I reassert to the backend on app start" —
  /// defaults to unavailable so every fresh login starts offline until the
  /// captain manually opts in.
  bool readIsAvailable() => _prefs.getBool(_isAvailableKey) ?? false;

  Future<void> saveIsAvailable(bool isAvailable) =>
      _prefs.setBool(_isAvailableKey, isAvailable);

  Future<void> save(CaptainOrderEntity order) =>
      _prefs.setString(_activeOrderKey, jsonEncode(_encode(order)));

  /// Moves the active order into the completed list — used when the captain
  /// marks a delivery done (no backend endpoint exists for this yet).
  Future<void> complete({required bool Function() isCurrentSession}) async {
    if (!isCurrentSession()) return;
    final active = read();
    if (active == null) return;
    final completed = readCompleted()..add(active);
    await _prefs.setString(
      _completedOrdersKey,
      jsonEncode(completed.map(_encode).toList()),
    );
    // A new session may have saved its own active order during the write.
    if (!isCurrentSession()) return;
    await _prefs.remove(_activeOrderKey);
  }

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
  Future<void> clearActive() => _prefs.remove(_activeOrderKey);

  /// Also drops the persisted availability toggle — logging out must not
  /// carry a previous "available" state into the next login.
  Future<void> clear() async {
    await _prefs.remove(_activeOrderKey);
    await _prefs.remove(_completedOrdersKey);
    await _prefs.remove(_isAvailableKey);
  }

  Map<String, dynamic> _encode(CaptainOrderEntity order) => CaptainOrderModel(
    id: order.id,
    formattedOrderId: order.formattedOrderId,
    type: order.type == CaptainOrderType.shipping ? 'SHIPPING' : 'SHOPPING',
    status: order.status,
    deliveryCost: order.deliveryCost,
    address: order.address,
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
