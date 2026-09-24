import 'dart:convert';

import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists which shops of a shopping order the captain has marked as
/// "collected" (picked up), keyed by order id, so it survives an app
/// restart mid-delivery — there is no backend concept of per-shop
/// collection status, this is purely a local checklist gate before the
/// captain can move on to the delivery-confirmation step.
@lazySingleton
class CollectedShopsStore {
  final SharedPreferences _prefs;
  CollectedShopsStore(this._prefs);

  static const _keyPrefix = 'captain_collected_shops_';

  Set<int> read(int orderId) {
    final raw = _prefs.getString('$_keyPrefix$orderId');
    if (raw == null) return {};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return {};
      return decoded.whereType<int>().toSet();
    } catch (_) {
      return {};
    }
  }

  Future<void> toggle(int orderId, int shopSequence, bool collected) async {
    final current = read(orderId);
    if (collected) {
      current.add(shopSequence);
    } else {
      current.remove(shopSequence);
    }
    await _prefs.setString('$_keyPrefix$orderId', jsonEncode(current.toList()));
  }

  Future<void> clear(int orderId) => _prefs.remove('$_keyPrefix$orderId');
}
