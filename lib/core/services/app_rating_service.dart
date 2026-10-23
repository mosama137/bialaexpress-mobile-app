import 'dart:async';
import 'dart:convert';

import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Tracks the local app-rating prompt lifecycle.
///
/// Counts completed orders cumulatively for the install (customer history and
/// captain deliveries share one counter) and stores when the prompt was last
/// shown. Rating state is intentionally not cleared by logout: the prompt is
/// about the app, not the signed-in account.
@lazySingleton
class AppRatingService {
  AppRatingService(this._prefs) {
    if (_prefs.getString(_firstLaunchKey) == null) {
      unawaited(
        _prefs.setString(_firstLaunchKey, DateTime.now().toIso8601String()),
      );
    }
  }

  final SharedPreferences _prefs;

  static const String _firstLaunchKey = 'app_rating_first_launch_at';
  static const String _completedOrdersKey = 'app_rating_completed_order_ids';
  static const String _lastPromptKey = 'app_rating_last_prompt_at';
  static const String _ratedKey = 'app_rating_rated';
  static const String _dismissedKey = 'app_rating_dismissed_forever';

  static const int requiredCompletedOrders = 3;
  static const Duration minimumAge = Duration(days: 7);
  static const Duration minimumInterval = Duration(days: 90);
  static const int _maxRememberedOrders = 200;

  DateTime get _now => DateTime.now();

  DateTime? get firstLaunchAt =>
      DateTime.tryParse(_prefs.getString(_firstLaunchKey) ?? '');

  DateTime? get lastPromptAt =>
      DateTime.tryParse(_prefs.getString(_lastPromptKey) ?? '');

  bool get isRated => _prefs.getBool(_ratedKey) ?? false;

  bool get isDismissedForever => _prefs.getBool(_dismissedKey) ?? false;

  Set<String> get _completedOrderIds {
    final raw = _prefs.getString(_completedOrdersKey);
    if (raw == null || raw.isEmpty) return <String>{};
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return <String>{};
      return decoded.whereType<String>().toSet();
    } catch (_) {
      return <String>{};
    }
  }

  /// Unique completed orders observed on this install.
  int get completedOrdersCount => _completedOrderIds.length;

  Future<void> recordCompletedOrders(Iterable<int> orderIds) async {
    final ids = _completedOrderIds;
    var changed = false;
    for (final id in orderIds) {
      if (ids.add(id.toString())) changed = true;
    }
    if (!changed) return;

    final values = ids.toList();
    final capped = values.length > _maxRememberedOrders
        ? values.sublist(values.length - _maxRememberedOrders)
        : values;
    await _prefs.setString(_completedOrdersKey, jsonEncode(capped));
  }

  /// True when all the product conditions are met. The caller still owns the
  /// "only on home screens / never in an active order" presentation rules.
  bool get canPrompt {
    if (isRated || isDismissedForever) return false;
    if (completedOrdersCount < requiredCompletedOrders) return false;

    final firstLaunch = firstLaunchAt;
    if (firstLaunch == null || _now.difference(firstLaunch) < minimumAge) {
      return false;
    }

    final lastPrompt = lastPromptAt;
    if (lastPrompt != null && _now.difference(lastPrompt) < minimumInterval) {
      return false;
    }

    return true;
  }

  Future<void> markPromptShown() =>
      _prefs.setString(_lastPromptKey, _now.toIso8601String());

  Future<void> markRated() => _prefs.setBool(_ratedKey, true);

  Future<void> dismissForever() => _prefs.setBool(_dismissedKey, true);
}
