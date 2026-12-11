import 'package:flutter/foundation.dart';
import 'package:injectable/injectable.dart';

import '../network/api_client.dart';
import '../network/api_endpoints.dart';
import 'storage_service.dart';

const String defaultOrderPressureMessage =
    'يوجد ضغط طلبات حالياً، قد يتأخر توصيل طلبك قليلاً عن المعتاد. شكراً لتفهمك!';

/// Tracks whether the backend currently reports high order volume so customer
/// screens can show a non-blocking delay notice without exposing any counts.
@lazySingleton
class OrderPressureController extends ChangeNotifier {
  OrderPressureController(this._apiClient, this._storage);

  final ApiClient _apiClient;
  final StorageService _storage;

  static const Duration _refreshThrottle = Duration(seconds: 15);

  bool _isBusy = false;
  String? _message;
  DateTime? _lastFetchedAt;
  Future<void>? _inFlight;
  bool _disposed = false;

  bool get isCustomer =>
      !_storage.isLoggingOut && _storage.getUserRole() == 'customer';

  bool get isBusy => isCustomer && _isBusy;

  String get message =>
      (_message != null && _message!.isNotEmpty)
          ? _message!
          : defaultOrderPressureMessage;

  Future<void> refresh({bool force = false}) {
    if (_disposed || !isCustomer) {
      _resetState();
      return Future.value();
    }
    final last = _lastFetchedAt;
    if (!force &&
        last != null &&
        DateTime.now().difference(last) < _refreshThrottle) {
      return _inFlight ?? Future.value();
    }
    return _inFlight ??= _fetch().whenComplete(() => _inFlight = null);
  }

  Future<void> _fetch() async {
    final generation = _storage.sessionGeneration;
    try {
      final response = await _apiClient.dio.get(ApiEndpoints.clientBusyStatus);
      if (_disposed || !isCustomer || !_storage.isCurrentSession(generation)) {
        return;
      }
      final body = response.data;
      if (body is! Map || body['success'] != true) return;
      final data = body['data'];
      if (data is! Map) return;

      final nextBusy = data['isBusy'] == true;
      final rawMessage = data['message'];
      final nextMessage =
          rawMessage is String && rawMessage.trim().isNotEmpty
              ? rawMessage.trim()
              : null;

      _lastFetchedAt = DateTime.now();
      if (_isBusy != nextBusy || _message != nextMessage) {
        _isBusy = nextBusy;
        _message = nextMessage;
        notifyListeners();
      }
    } catch (_) {
      // Informational only: keep the previous state and never block checkout.
    }
  }

  /// Resets cached order-pressure state immediately (e.g. on role switch/logout).
  void reset() => _resetState();

  void _resetState() {
    if (_isBusy || _message != null || _lastFetchedAt != null) {
      _isBusy = false;
      _message = null;
      _lastFetchedAt = null;
      notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    super.dispose();
  }
}
