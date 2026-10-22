import 'dart:convert';

import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persists which shops a captain marked as collected for immediate UI
/// feedback, keyed by order id. The backend `COMPLETED` shop status remains
/// authoritative after refreshes and restarts.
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
