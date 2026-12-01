import 'dart:async';
import 'dart:ui' show AppLifecycleState;

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:injectable/injectable.dart';

import '../network/api_client.dart';
import '../network/api_endpoints.dart';
import '../network/installed_app_headers.dart';
import 'storage_service.dart';

const _maxCoverageAccuracyMeters = 2500.0;
const _maxCoverageFixAge = Duration(minutes: 15);
const _locationAcquisitionTimeout = Duration(minutes: 1);

enum CoverageStatus {
  idle,
  checking,
  disabled,
  available,
  receptionClosed,
  outside,
  uncertain,
  denied,
  deniedForever,
  locationOff,
  locationRequired,
  offline,
  unavailable,
  metadataUnavailable,
  sessionEnded,
}

extension CoverageMessage on CoverageStatus {
  String get message => switch (this) {
    CoverageStatus.idle => 'سيتم التحقق من نطاق الخدمة قبل إرسال طلب جديد.',
    CoverageStatus.checking => 'جار التحقق من موقعك ونطاق الخدمة...',
    CoverageStatus.disabled =>
      'يمكنك إرسال طلب جديد دون التحقق من الموقع حالياً.',
    CoverageStatus.available =>
      'الخدمة متاحة في موقعك. سنعيد التحقق عند إرسال الطلب.',
    CoverageStatus.receptionClosed =>
      'لا يوجد كباتن متاحين الآن، نعتذر عن استقبال طلبك حاليًا. حاول مرة أخرى لاحقًا.',
    CoverageStatus.outside => 'خارج نطاق الخدمة',
    CoverageStatus.uncertain =>
      'دقة الموقع لا تكفي لتأكيد التغطية. انتقل إلى مكان مفتوح وفعل الموقع الدقيق ثم أعد المحاولة.',
    CoverageStatus.denied =>
      'يلزم السماح بالموقع أثناء استخدام التطبيق لإرسال طلب جديد. التصفح وطلباتك الحالية متاحة.',
    CoverageStatus.deniedForever =>
      'إذن الموقع مغلق. افتح إعدادات التطبيق واسمح بالموقع أثناء الاستخدام لإرسال طلب جديد.',
    CoverageStatus.locationOff =>
      !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
          ? 'خدمات الموقع مغلقة. على iPhone افتح الإعدادات > الخصوصية والأمان > خدمات الموقع وفعلها، ثم عد للتطبيق وأعد التحقق.'
          : 'خدمة الموقع مغلقة. فعلها من الإعدادات ثم أعد المحاولة لإرسال طلب جديد.',
    CoverageStatus.locationRequired =>
      'تعذر الحصول على موقع حديث. أعد المحاولة من مكان مفتوح قبل إرسال الطلب.',
    CoverageStatus.offline =>
      'تعذر التحقق من التغطية بسبب الاتصال. تحقق من الإنترنت وأعد المحاولة. طلباتك الحالية متاحة.',
    CoverageStatus.unavailable =>
      'خدمة التحقق من التغطية غير متاحة حالياً. حاول لاحقاً؛ يمكنك التصفح ومتابعة طلباتك.',
    CoverageStatus.metadataUnavailable =>
      InstalledAppHeaders.unavailableMessage,
    CoverageStatus.sessionEnded =>
      'تغيرت الجلسة. أعد فتح الطلب من حسابك الحالي.',
  };
}

class CoverageBlocked implements Exception {
  final CoverageStatus status;
  const CoverageBlocked(this.status);
}

class CoverageOrderCancelled implements Exception {
  const CoverageOrderCancelled();
}

class CoverageDecision {
  final CoverageStatus status;
  final int generation;
  final Map<String, dynamic>? location;
  const CoverageDecision(this.status, this.generation, [this.location]);

  bool get allowed =>
      status == CoverageStatus.disabled || status == CoverageStatus.available;
}

@lazySingleton
class ForegroundLocation {
  Future<Position>? _acquisition;
  void Function()? _cancel;

  Future<bool> isEnabled() => Geolocator.isLocationServiceEnabled();
  Future<LocationPermission> permission() => Geolocator.checkPermission();
  Future<LocationPermission> requestPermission() =>
      Geolocator.requestPermission();
  Stream<Position> positions([
    LocationAccuracy accuracy = LocationAccuracy.high,
  ]) => Geolocator.getPositionStream(
    locationSettings: LocationSettings(accuracy: accuracy),
  );

  Future<Position> current({Duration timeout = _locationAcquisitionTimeout}) =>
      _acquisition ??= _acquire(timeout, LocationAccuracy.high).whenComplete(
        () {
          _acquisition = null;
        },
      );

  /// Best-effort OS-cached fix for the live-stream timeout fallback. Returns
  /// null when the platform holds nothing usable, or when the cached fix is
  /// stale (>15 min) or inaccurate (>2500 m); never throws.
  Future<Position?> lastKnown() async {
    try {
      final position = await Geolocator.getLastKnownPosition();
      if (position == null) return null;
      if (!position.accuracy.isFinite ||
          position.accuracy <= 0 ||
          position.accuracy > _maxCoverageAccuracyMeters) {
        return null;
      }
      final age = DateTime.now().toUtc().difference(position.timestamp.toUtc());
      if (age > _maxCoverageFixAge ||
          age < const Duration(seconds: -30) ||
          !position.latitude.isFinite ||
          position.latitude.abs() > 90 ||
          !position.longitude.isFinite ||
          position.longitude.abs() > 180) {
        return null;
      }
      return position;
    } catch (_) {
      return null;
    }
  }

  Future<Position> _acquire(Duration timeout, LocationAccuracy accuracy) async {
    final stopwatch = Stopwatch()..start();
    final result = Completer<Position>();
    StreamSubscription<Position>? subscription;
    Timer? deadline;
    void fail(Object error) {
      if (!result.isCompleted) result.completeError(error);
    }

    _cancel = () =>
        fail(const CoverageBlocked(CoverageStatus.locationRequired));
    try {
      subscription = positions(accuracy).listen(
        (position) {
          final age = DateTime.now().toUtc().difference(
            position.timestamp.toUtc(),
          );
          final usable =
              position.accuracy.isFinite &&
              position.accuracy > 0 &&
              position.accuracy <= _maxCoverageAccuracyMeters &&
              age <= _maxCoverageFixAge &&
              age >= const Duration(seconds: -30) &&
              position.latitude.isFinite &&
              position.latitude.abs() <= 90 &&
              position.longitude.isFinite &&
              position.longitude.abs() <= 180;
          if (!result.isCompleted && usable) {
            stopwatch.stop();
            if (kDebugMode) {
              debugPrint(
                '[CoverageLocation] Acquired via stream (accuracy: ${position.accuracy}m, requested: $accuracy, age: ${age.inSeconds}s, duration: ${stopwatch.elapsedMilliseconds}ms)',
              );
            }
            result.complete(position);
          }
        },
        onError: (Object error) => fail(error),
        onDone: () =>
            fail(const CoverageBlocked(CoverageStatus.locationRequired)),
      );
      deadline = Timer(
        timeout,
        () => fail(TimeoutException('Location deadline')),
      );
      return await result.future;
    } finally {
      deadline?.cancel();
      _cancel = null;
      // Unlike getCurrentPosition's Dart timeout on iOS, cancelling the stream
      // invokes native stopUpdatingLocation. Finish cleanup before returning.
      await subscription?.cancel();
    }
  }

  void cancel() => _cancel?.call();

  Future<bool> openAppSettings() => Geolocator.openAppSettings();
  Future<bool> openLocationSettings() => Geolocator.openLocationSettings();
}

/// Owns only transient status, not a location cache or a navigation gate.
@lazySingleton
class CoverageController extends ChangeNotifier {
  final ApiClient _api;
  final StorageService _storage;
  final ForegroundLocation _location;
  CoverageController(this._api, this._storage, this._location) {
    _storage.addListener(syncSession);
    _storage.sessionInvalidation.addListener(_location.cancel);
  }

  CoverageStatus _status = CoverageStatus.idle;
  CoverageStatus get status => _status;
  Future<CoverageDecision>? _pending;
  CoverageDecision? _lastDecision;
  Completer<CoverageDecision>? _orderResolution;
  bool _orderActive = false;
  bool _orderCancelled = false;
  Timer? _locationGuidanceTimer;
  bool _locationGuidanceVisible = false;
  bool get locationGuidanceVisible => _locationGuidanceVisible;
  bool get orderFlowActive => _orderActive;
  bool _lastOrderSucceeded = false;
  bool get lastOrderSucceeded => _lastOrderSucceeded;
  bool consumeOrderSuccess() {
    final was = _lastOrderSucceeded;
    _lastOrderSucceeded = false;
    return was;
  }

  int? _generation;
  int? _disabledGeneration;
  bool _foreground = true;
  bool _settingsPending = false;
  bool _openingSettings = false;
  bool _retrying = false;
  bool _started = false;
  bool _checksEnabled = true;
  bool _disposed = false;
  bool _prompted = false;
  bool get isCustomer =>
      !_storage.isLoggingOut && _storage.getUserRole() == 'customer';

  bool _current(int generation) =>
      !_disposed && isCustomer && _storage.isCurrentSession(generation);

  void start({bool foreground = true}) {
    if (_started) return;
    _started = true;
    _foreground = foreground;
    syncSession();
  }

  /// A customer screen must be visible before an order check may start. This
  /// gates submission only; it never starts a check by itself.
  void setChecksEnabled(bool enabled) {
    if (_checksEnabled == enabled) return;
    _checksEnabled = enabled;
    if (!enabled) {
      _location.cancel();
      cancelOrder();
    }
  }

  void syncSession() {
    if (!_started || _disposed) return;
    final generation = isCustomer ? _storage.sessionGeneration : null;
    if (_generation == generation) return;
    _cancelAutoRetry();
    _location.cancel();
    cancelOrder();
    _generation = generation;
    _disabledGeneration = null;
    _prompted = false;
    _settingsPending = false;
    _set(CoverageStatus.idle);
  }

  void setForeground(bool foreground) {
    _foreground = foreground;
    if (!foreground) {
      _location.cancel();
      _stopLocationGuidance();
    }
    if (!foreground || !isCustomer || !_checksEnabled) return;
    // Only re-check when the user explicitly opened settings from a failed
    // order check. Opening the app or returning from the background never
    // starts location work.
    if (_settingsPending) {
      _settingsPending = false;
      unawaited(check());
    } else if (_orderActive &&
        _orderResolution != null &&
        _shouldAutoRetry(_status)) {
      _scheduleAutoRetry(_generation ?? _storage.sessionGeneration);
    }
  }

  void onLifecycleState(AppLifecycleState state) {
    // Permission sheets temporarily make the app inactive, not backgrounded.
    if (state != AppLifecycleState.inactive) {
      setForeground(state == AppLifecycleState.resumed);
    }
  }

  void _set(CoverageStatus status) {
    if (_disposed) return;
    _status = status;
    notifyListeners();
  }

  /// A submission always acquires its own fresh fix and never reuses an
  /// earlier result, even if a check is still in flight.
  Future<CoverageDecision> check({
    bool fresh = false,
    bool prompt = false,
  }) async {
    final generation = _storage.sessionGeneration;
    if (!_current(generation)) {
      return CoverageDecision(CoverageStatus.sessionEnded, generation);
    }
    while (_pending != null) {
      final result = await _pending!;
      if (!_current(generation)) {
        return CoverageDecision(CoverageStatus.sessionEnded, generation);
      }
      if (!fresh && result.generation == generation) return result;
    }
    if (!_foreground || !_checksEnabled) {
      return CoverageDecision(CoverageStatus.locationRequired, generation);
    }
    final operation = _check(generation, prompt: prompt, fresh: fresh);
    _pending = operation;
    try {
      return await operation;
    } finally {
      if (identical(_pending, operation)) _pending = null;
    }
  }

  /// Runs a fresh order check. After coverage allows it, the caller posts the
  /// original order immediately. Recoverable location failures remain pending.
  Future<CoverageDecision> checkForOrder() async {
    final generation = _storage.sessionGeneration;
    if (!_current(generation)) {
      return CoverageDecision(CoverageStatus.sessionEnded, generation);
    }
    if (_orderActive) {
      throw const CoverageBlocked(CoverageStatus.sessionEnded);
    }
    _orderActive = true;
    _orderCancelled = false;
    if (!_disposed) notifyListeners();
    try {
      var decision = await check(fresh: true, prompt: true);
      if (_orderCancelled) throw const CoverageOrderCancelled();
      if (!_current(decision.generation)) {
        throw const CoverageBlocked(CoverageStatus.sessionEnded);
      }
      if (!decision.allowed && _settingsCanResolve(decision.status)) {
        decision = await _awaitSettingsResolution(decision.generation);
      }
      ensureCurrent(decision);
      _lastOrderSucceeded = true;
      return decision;
    } finally {
      if (_orderCancelled) _set(CoverageStatus.idle);
      _orderActive = false;
      _cancelOrderWaiters();
      if (!_disposed) notifyListeners();
    }
  }

  bool _settingsCanResolve(CoverageStatus status) =>
      status == CoverageStatus.locationOff ||
      status == CoverageStatus.deniedForever ||
      status == CoverageStatus.locationRequired;

  Timer? _autoRetryTimer;

  bool _shouldAutoRetry(CoverageStatus status) =>
      status == CoverageStatus.locationRequired ||
      status == CoverageStatus.uncertain ||
      status == CoverageStatus.unavailable;

  void _scheduleAutoRetry(int generation) {
    if (_autoRetryTimer?.isActive == true ||
        !_orderActive ||
        !_foreground ||
        !_checksEnabled ||
        !_current(generation) ||
        _orderResolution == null ||
        _orderResolution!.isCompleted) {
      return;
    }
    if (!_shouldAutoRetry(_status)) {
      return;
    }
    final delay = _status == CoverageStatus.unavailable
        ? const Duration(seconds: 2)
        : const Duration(seconds: 1);
    _autoRetryTimer = Timer(delay, () async {
      _autoRetryTimer = null;
      if (!_disposed &&
          _orderActive &&
          _current(generation) &&
          _orderResolution != null &&
          !_orderResolution!.isCompleted &&
          _shouldAutoRetry(_status)) {
        try {
          await check(fresh: true, prompt: true);
        } catch (_) {}
      }
    });
  }

  void _cancelAutoRetry() {
    _autoRetryTimer?.cancel();
    _autoRetryTimer = null;
  }

  Future<CoverageDecision> _awaitSettingsResolution(int generation) {
    final completer = Completer<CoverageDecision>();
    _orderResolution = completer;
    void onStatus() {
      if (completer.isCompleted) return;
      if (!_current(generation)) {
        completer.completeError(
          const CoverageBlocked(CoverageStatus.sessionEnded),
        );
        return;
      }
      final decision = _lastDecision;
      if (decision != null &&
          decision.generation == generation &&
          decision.allowed) {
        _cancelAutoRetry();
        completer.complete(decision);
        return;
      }
      if (_shouldAutoRetry(_status)) {
        _scheduleAutoRetry(generation);
      }
    }

    addListener(onStatus);
    onStatus();
    return completer.future.whenComplete(() {
      _cancelAutoRetry();
      removeListener(onStatus);
      if (identical(_orderResolution, completer)) _orderResolution = null;
    });
  }

  void cancelOrder() {
    _orderCancelled = true;
    _location.cancel();
    _stopLocationGuidance();
    _cancelAutoRetry();
    final resolution = _orderResolution;
    if (resolution != null && !resolution.isCompleted) {
      resolution.completeError(const CoverageOrderCancelled());
    }
  }

  void _cancelOrderWaiters() {
    _cancelAutoRetry();
    final resolution = _orderResolution;
    if (resolution != null && !resolution.isCompleted) {
      resolution.completeError(const CoverageOrderCancelled());
    }
    _orderResolution = null;
  }

  Future<CoverageDecision> _check(
    int generation, {
    required bool prompt,
    bool fresh = false,
  }) async {
    _set(CoverageStatus.checking);
    CoverageDecision finish(
      CoverageStatus status, [
      Map<String, dynamic>? location,
    ]) {
      if (!_current(generation)) {
        return CoverageDecision(CoverageStatus.sessionEnded, generation);
      }
      final decision = CoverageDecision(status, generation, location);
      _lastDecision = decision;
      _set(status);
      return decision;
    }

    void guard() {
      if (!_current(generation)) {
        throw const CoverageBlocked(CoverageStatus.sessionEnded);
      }
      if (!_foreground || !_checksEnabled) {
        throw const CoverageBlocked(CoverageStatus.locationRequired);
      }
    }

    final options = Options(
      extra: {ApiClient.sessionGenerationKey: generation},
    );
    try {
      if (!fresh && _disabledGeneration == generation) {
        return finish(CoverageStatus.disabled);
      }
      try {
        final probe = await _api.dio.post(
          ApiEndpoints.clientCoverageCheck,
          data: <String, dynamic>{},
          options: options,
        );
        guard();
        if (_parse(probe.data) == CoverageStatus.disabled) {
          _disabledGeneration = generation;
          return finish(CoverageStatus.disabled);
        }
        return finish(CoverageStatus.unavailable);
      } on DioException catch (error) {
        guard();
        if (error.response?.statusCode != 400 ||
            _code(error) != 'LOCATION_REQUIRED') {
          rethrow;
        }
      }
      if (!await _location.isEnabled()) {
        return finish(CoverageStatus.locationOff);
      }
      guard();
      var permission = await _location.permission();
      guard();
      if (permission == LocationPermission.denied && (prompt || !_prompted)) {
        _prompted = true;
        permission = await _location.requestPermission();
        guard();
      }
      if (permission == LocationPermission.deniedForever) {
        return finish(CoverageStatus.deniedForever);
      }
      if (permission != LocationPermission.always &&
          permission != LocationPermission.whileInUse) {
        return finish(CoverageStatus.denied);
      }
      final position = await () async {
        Position? cached;
        try {
          cached = await _location.lastKnown();
        } catch (_) {}
        if (cached != null) {
          if (kDebugMode) {
            final age = DateTime.now().toUtc().difference(
              cached.timestamp.toUtc(),
            );
            debugPrint(
              '[CoverageLocation] Instant fix from lastKnown (accuracy: ${cached.accuracy}m, age: ${age.inSeconds}s)',
            );
          }
          return cached;
        }
        try {
          if (_orderActive) _startLocationGuidance();
          return await _location.current();
        } on TimeoutException {
          Position? fallback;
          try {
            fallback = await _location.lastKnown();
          } catch (_) {}
          if (fallback != null) return fallback;
          if (kDebugMode) {
            debugPrint(
              '[CoverageLocation] Stream timeout and no valid cached lastKnown position',
            );
          }
          throw const CoverageBlocked(CoverageStatus.locationRequired);
        } catch (_) {
          throw const CoverageBlocked(CoverageStatus.locationRequired);
        } finally {
          _stopLocationGuidance();
        }
      }();
      guard();
      if (_orderCancelled) throw const CoverageOrderCancelled();
      if (!position.accuracy.isFinite ||
          position.accuracy <= 0 ||
          position.accuracy > _maxCoverageAccuracyMeters) {
        if (kDebugMode) {
          debugPrint(
            '[CoverageLocation] Position accuracy insufficient: ${position.accuracy}m',
          );
        }
        return finish(CoverageStatus.uncertain);
      }
      final age = DateTime.now().toUtc().difference(position.timestamp.toUtc());
      if (age > _maxCoverageFixAge ||
          age < const Duration(seconds: -30) ||
          !position.latitude.isFinite ||
          position.latitude.abs() > 90 ||
          !position.longitude.isFinite ||
          position.longitude.abs() > 180) {
        if (kDebugMode) {
          debugPrint(
            '[CoverageLocation] Position timestamp/coordinates invalid or stale (age: ${age.inSeconds}s)',
          );
        }
        return finish(CoverageStatus.locationRequired);
      }
      final location = <String, dynamic>{
        'latitude': position.latitude,
        'longitude': position.longitude,
        'accuracy': position.accuracy,
        'capturedAt': position.timestamp.toUtc().toIso8601String(),
      };
      final response = await _api.dio.post(
        ApiEndpoints.clientCoverageCheck,
        data: location,
        options: options,
      );
      guard();
      final status = _parse(response.data);
      if (kDebugMode) {
        debugPrint(
          '[CoverageLocation] Final coverage response status: $status',
        );
      }
      return finish(
        status,
        status == CoverageStatus.available ? location : null,
      );
    } on CoverageBlocked catch (error) {
      return finish(error.status);
    } on DioException catch (error) {
      return finish(statusForError(error) ?? CoverageStatus.unavailable);
    } on LocationServiceDisabledException {
      return finish(CoverageStatus.locationOff);
    } on PermissionDeniedException {
      return finish(CoverageStatus.denied);
    } on TimeoutException {
      return finish(CoverageStatus.locationRequired);
    } catch (_) {
      return finish(CoverageStatus.unavailable);
    }
  }

  void _startLocationGuidance() {
    _locationGuidanceTimer?.cancel();
    _locationGuidanceVisible = false;
    _locationGuidanceTimer = Timer(const Duration(seconds: 10), () {
      if (_orderActive && _foreground && !_orderCancelled && !_disposed) {
        _locationGuidanceVisible = true;
        notifyListeners();
      }
    });
  }

  void _stopLocationGuidance() {
    _locationGuidanceTimer?.cancel();
    _locationGuidanceTimer = null;
    if (_locationGuidanceVisible) {
      _locationGuidanceVisible = false;
      if (!_disposed) notifyListeners();
    }
  }

  static String? _code(DioException error) {
    final data = error.response?.data;
    return data is Map && data['error'] is String
        ? data['error'] as String
        : null;
  }

  static CoverageStatus? statusForError(DioException error) {
    if (error.error == InstalledAppHeaders.unavailableCode) {
      return CoverageStatus.metadataUnavailable;
    }
    // Genuine closed reception: the order-reception guard answers 503 with
    // UNAVAILABLE_CAPTAINS. A stale 500 mislabelled with the same code keeps
    // the old behaviour (silent repository retry, no full-screen message).
    if (_code(error) == 'UNAVAILABLE_CAPTAINS' &&
        error.response?.statusCode == 503) {
      return CoverageStatus.receptionClosed;
    }
    final status = switch (_code(error)) {
      'OUTSIDE_COVERAGE' => CoverageStatus.outside,
      'LOCATION_UNCERTAIN' => CoverageStatus.uncertain,
      'LOCATION_REQUIRED' => CoverageStatus.locationRequired,
      'COVERAGE_UNAVAILABLE' => CoverageStatus.unavailable,
      _ => null,
    };
    if (status != null) return status;
    if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.sendTimeout ||
        error.type == DioExceptionType.receiveTimeout) {
      return CoverageStatus.offline;
    }
    return null;
  }

  CoverageStatus _parse(dynamic envelope) {
    if (envelope is! Map ||
        envelope['success'] != true ||
        envelope['data'] is! Map) {
      return CoverageStatus.unavailable;
    }
    return switch (envelope['data']['status']) {
      'DISABLED' => CoverageStatus.disabled,
      'AVAILABLE' => CoverageStatus.available,
      'OUTSIDE_COVERAGE' => CoverageStatus.outside,
      'LOCATION_UNCERTAIN' => CoverageStatus.uncertain,
      _ => CoverageStatus.unavailable,
    };
  }

  void ensureCurrent(CoverageDecision decision) {
    if (!_current(decision.generation)) {
      throw const CoverageBlocked(CoverageStatus.sessionEnded);
    }
    if (!decision.allowed) throw CoverageBlocked(decision.status);
  }

  void orderRejected(DioException error, int generation) {
    final status = statusForError(error);
    if (_current(generation) && status != null) _set(status);
  }

  /// Returns false only when required settings could not be opened.
  Future<bool> retry() async {
    _cancelAutoRetry();
    final generation = _storage.sessionGeneration;
    if (_retrying ||
        _openingSettings ||
        _pending != null ||
        !_current(generation) ||
        !_foreground ||
        !_checksEnabled) {
      return true;
    }
    _retrying = true;
    try {
      // Recheck policy and device state rather than acting on a stale warning.
      final decision = await check(prompt: true);
      if (!_current(generation) || !_foreground || !_checksEnabled) {
        return true;
      }
      if (decision.status != CoverageStatus.locationOff &&
          decision.status != CoverageStatus.deniedForever) {
        return true;
      }
      final opened = await openSettings();
      return !_current(generation) || opened;
    } finally {
      _retrying = false;
    }
  }

  Future<bool> openSettings() async {
    final generation = _storage.sessionGeneration;
    if (_openingSettings ||
        _pending != null ||
        !_current(generation) ||
        !_foreground ||
        !_checksEnabled) {
      return false;
    }
    _openingSettings = true;
    _settingsPending = true;
    try {
      // iOS exposes app settings, not a public deep link to the global GPS switch.
      final opened =
          await (_status == CoverageStatus.locationOff &&
                  !kIsWeb &&
                  defaultTargetPlatform == TargetPlatform.android
              ? _location.openLocationSettings()
              : _location.openAppSettings());
      if (!opened && _current(generation)) _settingsPending = false;
      return opened;
    } catch (_) {
      if (_current(generation)) _settingsPending = false;
      return false;
    } finally {
      _openingSettings = false;
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _cancelAutoRetry();
    _stopLocationGuidance();
    _location.cancel();
    _cancelOrderWaiters();
    _storage.sessionInvalidation.removeListener(_location.cancel);
    _storage.removeListener(syncSession);
    super.dispose();
  }
}
