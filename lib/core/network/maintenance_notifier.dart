import 'package:flutter/foundation.dart';

/// Global "backend is in maintenance" flag, driven by 503 responses in
/// [ApiClient]'s interceptor and consumed by the router as a
/// `refreshListenable` so every route re-evaluates the moment it flips.
///
/// Plain global (same shape as `appRouter`) rather than a GetIt/@injectable
/// singleton: the router is a top-level `final` built before DI is
/// guaranteed configured, so it can't resolve this out of GetIt.
class MaintenanceNotifier extends ChangeNotifier {
  bool _isDown = false;
  bool get isDown => _isDown;

  /// Where the user was standing when maintenance hit, so recovery puts them
  /// back there instead of dumping everyone on splash.
  ///
  /// ponytail: location string only — a route's `extra` payload (e.g. the
  /// `isOutside` bool of /customer/shipping_request) is not preserved and
  /// falls back to its default on return. Store the extra too if that ever
  /// matters.
  String? returnLocation;

  void markDown() {
    if (_isDown) return;
    _isDown = true;
    notifyListeners();
  }

  void markUp() {
    if (!_isDown) return;
    _isDown = false;
    notifyListeners();
  }
}

final maintenanceNotifier = MaintenanceNotifier();
