import 'dart:async';
import 'dart:convert';

import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

class AppNotification {
  final String title;
  final String body;
  final DateTime receivedAt;
  final String? imageUrl;
  bool read;

  AppNotification({
    required this.title,
    required this.body,
    required this.receivedAt,
    this.imageUrl,
    this.read = false,
  });

  Map<String, dynamic> toJson() => {
    'title': title,
    'body': body,
    'receivedAt': receivedAt.toIso8601String(),
    if (imageUrl != null && imageUrl!.isNotEmpty) 'imageUrl': imageUrl,
    'read': read,
  };

  factory AppNotification.fromJson(Map<String, dynamic> json) {
    final rawImage = (json['imageUrl'] as String?)?.trim();
    return AppNotification(
      title: json['title'] as String? ?? '',
      body: json['body'] as String? ?? '',
      receivedAt:
          DateTime.tryParse(json['receivedAt'] as String? ?? '') ??
          DateTime.now(),
      imageUrl: (rawImage != null && rawImage.isNotEmpty) ? rawImage : null,
      read: json['read'] as bool? ?? false,
    );
  }
}

/// Persists received push notifications so client/captain can revisit them
/// from the bell icon. Keyed per logged-in user id — client and captain
/// accounts sharing the same device (and therefore the same FCM token) must
/// not see each other's notification history. Written directly against
/// SharedPreferences (no GetIt) so it's also reachable from the background
/// FCM isolate in fcm_service.dart.
@lazySingleton
class NotificationStore {
  final SharedPreferences _prefs;
  final _changes = StreamController<void>.broadcast();
  NotificationStore(this._prefs);

  /// Fires whenever notifications are added, read, removed, or cleared so UI
  /// badges update reactively without manual rebuild hooks.
  Stream<void>? get changes => _changes.stream;

  void _notifyChanged() {
    if (!_changes.isClosed) _changes.add(null);
  }

  void dispose() {
    _changes.close();
  }

  static const _maxStored = 100;

  /// Must match StorageService's private `_userIdKey` — duplicated here
  /// because the background isolate can't reach StorageService via GetIt.
  static const _userIdKey = 'user_id';
  static const _keyPrefix = 'received_notifications_';
  static const _anonymousKey = '${_keyPrefix}anonymous';

  static String _keyFor(SharedPreferences prefs) {
    final userId = prefs.getInt(_userIdKey);
    return userId == null ? _anonymousKey : '$_keyPrefix$userId';
  }

  String get _key => _keyFor(_prefs);

  List<AppNotification> readAll() {
    final raw = _prefs.getString(_key);
    if (raw == null) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return [];
      return decoded
          .whereType<Map<String, dynamic>>()
          .map(AppNotification.fromJson)
          .toList()
          .reversed
          .toList();
    } catch (_) {
      return [];
    }
  }

  String? _cachedKey;
  int? _cachedUnreadCount;

  void _invalidateUnreadCache() {
    _cachedKey = null;
    _cachedUnreadCount = null;
  }

  int get unreadCount {
    final key = _key;
    if (_cachedKey == key && _cachedUnreadCount != null) {
      return _cachedUnreadCount!;
    }
    final count = readAll().where((n) => !n.read).length;
    _cachedKey = key;
    _cachedUnreadCount = count;
    return count;
  }

  /// Reloads SharedPreferences from disk so notifications persisted by the
  /// background FCM isolate become visible immediately on resume.
  Future<void> reload() async {
    try {
      await _prefs.reload();
    } catch (_) {
      // Ignore in test environments where reload may be unsupported.
    }
    _invalidateUnreadCache();
    _notifyChanged();
  }

  Future<void> markAllRead() async {
    final all = readAll()..forEach((n) => n.read = true);
    await _writeNewestFirst(all);
    _cachedKey = _key;
    _cachedUnreadCount = 0;
    _notifyChanged();
  }

  Future<void> clearAll() async {
    await _prefs.remove(_key);
    _cachedKey = _key;
    _cachedUnreadCount = 0;
    _notifyChanged();
  }

  /// Removes the notification matching [target] (identity via receivedAt,
  /// unique per stored entry) and returns its index in the newest-first list
  /// so callers can re-insert it at the same spot on undo.
  Future<int> remove(AppNotification target) async {
    final newestFirst = readAll();
    final index = newestFirst.indexWhere(
      (n) => n.receivedAt == target.receivedAt,
    );
    if (index == -1) return -1;
    newestFirst.removeAt(index);
    await _writeNewestFirst(newestFirst);
    _cachedKey = _key;
    _cachedUnreadCount = newestFirst.where((n) => !n.read).length;
    _notifyChanged();
    return index;
  }

  /// Re-inserts [notification] at [index] in the newest-first list (undo).
  Future<void> insertAt(int index, AppNotification notification) async {
    final newestFirst = readAll();
    final clampedIndex = index.clamp(0, newestFirst.length);
    newestFirst.insert(clampedIndex, notification);
    await _writeNewestFirst(newestFirst);
    _cachedKey = _key;
    _cachedUnreadCount = newestFirst.where((n) => !n.read).length;
    _notifyChanged();
  }

  Future<void> add(AppNotification notification) async {
    await addFromPrefs(_prefs, notification);
    _invalidateUnreadCache();
    _notifyChanged();
  }

  /// Static so the background FCM isolate can persist without a GetIt instance.
  static Future<void> addFromPrefs(
    SharedPreferences prefs,
    AppNotification notification,
  ) async {
    final key = _keyFor(prefs);
    final raw = prefs.getString(key);
    // Runs in the background isolate, where a throw is an unhandled error that
    // silently drops the incoming notification. An unreadable backlog is worth
    // discarding to keep delivering new ones.
    List<AppNotification> existing;
    try {
      final parsed = raw == null ? const [] : jsonDecode(raw);
      existing = parsed is! List
          ? <AppNotification>[]
          : parsed.whereType<Map<String, dynamic>>().map(AppNotification.fromJson).toList();
    } catch (_) {
      existing = <AppNotification>[];
    }
    final list = existing..add(notification);
    final trimmed = list.length > _maxStored
        ? list.sublist(list.length - _maxStored)
        : list;
    await prefs.setString(
      key,
      jsonEncode(trimmed.map((n) => n.toJson()).toList()),
    );
  }

  Future<void> _writeNewestFirst(List<AppNotification> newestFirst) async {
    final oldestFirst = newestFirst.reversed.toList();
    await _prefs.setString(
      _key,
      jsonEncode(oldestFirst.map((n) => n.toJson()).toList()),
    );
  }

  static String? extractImageUrl(RemoteMessage message) {
    final candidates = <String?>[
      message.notification?.android?.imageUrl,
      message.notification?.apple?.imageUrl,
      message.data['imageUrl']?.toString(),
    ];
    for (final raw in candidates) {
      final trimmed = raw?.trim();
      if (trimmed != null &&
          (trimmed.startsWith('https://') || trimmed.startsWith('http://'))) {
        return trimmed;
      }
    }
    return null;
  }

  static AppNotification fromRemoteMessage(RemoteMessage message) =>
      AppNotification(
        title: message.notification?.title ?? 'إشعار جديد',
        body: message.notification?.body ?? '',
        receivedAt: DateTime.now(),
        imageUrl: extractImageUrl(message),
      );
}

Future<void> persistRemoteMessage(RemoteMessage message) async {
  try {
    final prefs = await SharedPreferences.getInstance();
    await NotificationStore.addFromPrefs(
      prefs,
      NotificationStore.fromRemoteMessage(message),
    );
  } catch (e) {
    if (kDebugMode) debugPrint('[notifications] persist failed: $e');
  }
}
