import 'dart:convert';
import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

class CachedValue<T> {
  final T value;
  final DateTime cachedAt;
  const CachedValue(this.value, this.cachedAt);
}

/// Generic last-known-value cache on top of the app's existing
/// SharedPreferences dependency — every entry is namespaced by [key] and
/// stamped with when it was written, so callers can show "cached, updated
/// at X" instead of pretending stale data is fresh.
@lazySingleton
class CacheStore {
  final SharedPreferences _prefs;
  CacheStore(this._prefs);

  static const _prefixKey = 'offline_cache_';

  Future<void> save(String key, Map<String, dynamic> json) {
    final envelope = {'cachedAt': DateTime.now().toIso8601String(), 'data': json};
    return _prefs.setString('$_prefixKey$key', jsonEncode(envelope));
  }

  /// Never throws: a cache entry written by an older build (or truncated by a
  /// kill mid-write) would otherwise take down whatever screen reads it, and
  /// stay broken across restarts since the bad value is never rewritten.
  /// Anything unreadable is dropped so the next successful fetch re-seeds it.
  Future<CachedValue<T>?> read<T>(String key, T Function(Map<String, dynamic>) fromJson) async {
    final raw = _prefs.getString('$_prefixKey$key');
    if (raw == null) return null;
    try {
      final envelope = jsonDecode(raw);
      if (envelope is! Map<String, dynamic>) {
        await _evict(key);
        return null;
      }
      final data = envelope['data'];
      final cachedAtRaw = envelope['cachedAt'] as String?;
      final cachedAt = cachedAtRaw != null ? DateTime.tryParse(cachedAtRaw) : null;
      if (data is! Map<String, dynamic> || cachedAt == null) {
        await _evict(key);
        return null;
      }
      return CachedValue(fromJson(data), cachedAt);
    } catch (_) {
      await _evict(key);
      return null;
    }
  }

  Future<DateTime?> cachedAt(String key) async {
    final raw = _prefs.getString('$_prefixKey$key');
    if (raw == null) return null;
    try {
      final envelope = jsonDecode(raw);
      if (envelope is! Map<String, dynamic>) return null;
      final cachedAtRaw = envelope['cachedAt'] as String?;
      return cachedAtRaw != null ? DateTime.tryParse(cachedAtRaw) : null;
    } catch (_) {
      return null;
    }
  }

  Future<void> clearAll() async {
    final keys = _prefs
        .getKeys()
        .where((key) => key.startsWith(_prefixKey))
        .toList();
    if (keys.isEmpty) return;
    await Future.wait(keys.map(_prefs.remove));
  }

  Future<void> _evict(String key) => _prefs.remove('$_prefixKey$key');
}
