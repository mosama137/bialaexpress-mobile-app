import 'dart:async';

import '../di/injection.dart';
import '../network/connectivity_cubit.dart';

/// Schedules bounded exponential-backoff retries that pause while offline and
/// resume once connectivity returns, preventing infinite 2-second retry storms.
class RetryScheduler {
  RetryScheduler({
    this.initialDelay = const Duration(seconds: 2),
    this.maxDelay = const Duration(seconds: 16),
    this.maxAttempts = 4,
    ConnectivityCubit? connectivity,
  }) : _connectivity = connectivity;

  final Duration initialDelay;
  final Duration maxDelay;
  final int maxAttempts;
  final ConnectivityCubit? _connectivity;

  Timer? _timer;
  StreamSubscription<ConnectivityState>? _connectivitySub;
  int _attempts = 0;
  bool _disposed = false;

  ConnectivityCubit? get _resolvedConnectivity {
    if (_connectivity != null) return _connectivity;
    return getIt.isRegistered<ConnectivityCubit>()
        ? getIt<ConnectivityCubit>()
        : null;
  }

  /// Schedules [action] using exponential backoff, or waits until connectivity
  /// returns if currently offline. No-ops once [maxAttempts] is reached.
  void schedule(void Function() action) {
    if (_disposed) return;
    cancel();

    final connectivity = _resolvedConnectivity;
    if (connectivity != null && connectivity.isOffline) {
      _connectivitySub = connectivity.stream.listen((state) {
        if (_disposed) return;
        if (state is ConnectivityOnline) {
          _connectivitySub?.cancel();
          _connectivitySub = null;
          _attempts = 0;
          action();
        }
      });
      return;
    }

    if (_attempts >= maxAttempts) return;
    final multiplier = 1 << _attempts;
    final rawMs = initialDelay.inMilliseconds * multiplier;
    final clampedMs = rawMs > maxDelay.inMilliseconds
        ? maxDelay.inMilliseconds
        : rawMs;
    _attempts++;
    _timer = Timer(Duration(milliseconds: clampedMs), () {
      if (!_disposed) action();
    });
  }

  /// Resets the retry counter (call after a successful fetch or manual retry).
  void reset() {
    _attempts = 0;
    cancel();
  }

  /// Cancels any pending retry timer or connectivity listener without resetting
  /// the attempt counter.
  void cancel() {
    _timer?.cancel();
    _timer = null;
    _connectivitySub?.cancel();
    _connectivitySub = null;
  }

  void dispose() {
    _disposed = true;
    cancel();
  }
}
