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
const _reducedAccuracyQuickTimeout = Duration(seconds: 5);
const _stageMediumTimeout = Duration(seconds: 25);
const _stageHighTimeout = Duration(seconds: 30);
const _stageLowFallbackTimeout = Duration(seconds: 20);
const _serverClockDeadband = Duration(seconds: 5);

const _httpMonths = <String, int>{
  'jan': 1,
  'feb': 2,
  'mar': 3,
  'apr': 4,
  'may': 5,
  'jun': 6,
  'jul': 7,
  'aug': 8,
  'sep': 9,
  'oct': 10,
  'nov': 11,
  'dec': 12,
};

final _rfc1123DatePattern = RegExp(
  r'^[A-Za-z]{3},\s+(\d{1,2})\s+([A-Za-z]{3})\s+(\d{4})\s+(\d{2}):(\d{2}):(\d{2})\s+GMT$',
);

DateTime? _parseHttpDate(String? raw) {
  if (raw == null) return null;
  final match = _rfc1123DatePattern.firstMatch(raw.trim());
  if (match == null) return null;
  final month = _httpMonths[match.group(2)!.toLowerCase()];
  if (month == null) return null;
  final day = int.tryParse(match.group(1)!);
  final year = int.tryParse(match.group(3)!);
  final hour = int.tryParse(match.group(4)!);
  final minute = int.tryParse(match.group(5)!);
  final second = int.tryParse(match.group(6)!);
  if (day == null ||
      year == null ||
      hour == null ||
      minute == null ||
      second == null ||
      day < 1 ||
      day > 31 ||
      hour > 23 ||
      minute > 59 ||
      second > 59) {
    return null;
  }
  return DateTime.utc(year, month, day, hour, minute, second);
}

Duration _parseServerClockOffset(Headers? headers, {DateTime? now}) {
  final serverTime = _parseHttpDate(headers?.value('date'));
  if (serverTime == null) return Duration.zero;
  final deviceNow = (now ?? DateTime.now()).toUtc();
  final offset = serverTime.difference(deviceNow);
  if (offset.abs() < _serverClockDeadband) return Duration.zero;
  return offset;
}

/// Validates a fix timestamp against the API freshness window (<= 15 min old,
/// <= 30 s future) and returns a server-aligned UTC timestamp when the device
/// clock is skewed. Returns null when stale or implausibly future under both
/// device and server clocks.
@visibleForTesting
DateTime? resolveCoverageCapturedAt(
  DateTime fixTimestamp, {
  Duration clockOffset = Duration.zero,
  DateTime? now,
}) {
  final deviceNow = (now ?? DateTime.now()).toUtc();
  final fixUtc = fixTimestamp.toUtc();
  final serverNow = deviceNow.add(clockOffset);

  bool inWindow(Duration age) =>
      age <= _maxCoverageFixAge && age >= const Duration(seconds: -30);

  final serverAge = serverNow.difference(fixUtc);
  if (inWindow(serverAge)) {
    return fixUtc;
  }

  if (clockOffset != Duration.zero) {
    final deviceAge = deviceNow.difference(fixUtc);
    if (inWindow(deviceAge)) {
      return serverNow.subtract(deviceAge);
    }
  }

  return null;
}

bool _hasValidCoordinates(Position position) =>
    position.latitude.isFinite &&
    position.latitude.abs() <= 90 &&
    position.longitude.isFinite &&
    position.longitude.abs() <= 180;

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
  void Function()? _cancelStage;
  bool _cancelled = false;

  Future<bool> isEnabled() => Geolocator.isLocationServiceEnabled();
  Future<LocationPermission> permission() => Geolocator.checkPermission();
  Future<LocationPermission> requestPermission() =>
      Geolocator.requestPermission();
  Future<LocationAccuracyStatus> locationAccuracy() async {
    try {
      return await Geolocator.getLocationAccuracy();
    } catch (_) {
      return LocationAccuracyStatus.unknown;
    }
  }

  Stream<Position> positions([
    LocationAccuracy accuracy = LocationAccuracy.medium,
    bool forceLocationManager = false,
  ]) {
    final LocationSettings settings;
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      settings = AndroidSettings(
        accuracy: accuracy,
        intervalDuration: const Duration(seconds: 1),
        forceLocationManager: forceLocationManager,
      );
    } else if (!kIsWeb &&
        (defaultTargetPlatform == TargetPlatform.iOS ||
            defaultTargetPlatform == TargetPlatform.macOS)) {
      settings = AppleSettings(accuracy: accuracy);
    } else {
      settings = LocationSettings(accuracy: accuracy);
    }
    return Geolocator.getPositionStream(locationSettings: settings);
  }

  /// Acquires a fresh usable fix across indoor-friendly stages:
  /// 1. `medium` (Wi-Fi / cell balanced — 25s)
  /// 2. `high` (GPS + fused — 30s)
  /// 3. `low` (+ `forceLocationManager` on Android — 20s)
  ///
  /// When [reducedAccuracy] is true (OS Approximate Location), runs a quick 5s
  /// check and fails fast with [CoverageStatus.uncertain] if accuracy stays
  /// above 2500m. When [timeout] is explicitly supplied, runs a single stage.
  Future<Position> current({
    Duration? timeout,
    bool reducedAccuracy = false,
    Duration clockOffset = Duration.zero,
  }) => _acquisition ??= _acquireStaged(
    overrideTimeout: timeout,
    reducedAccuracy: reducedAccuracy,
    clockOffset: clockOffset,
  ).whenComplete(() {
    _acquisition = null;
  });

  /// Best-effort OS-cached fix for instant checks and timeout fallback.
  /// Returns null when the platform holds nothing usable, or when the cached
  /// fix is stale (>15 min) or inaccurate (>2500 m); never throws.
  Future<Position?> lastKnown({Duration clockOffset = Duration.zero}) async {
    try {
      final position = await Geolocator.getLastKnownPosition();
      if (position == null) return null;
      if (!position.accuracy.isFinite ||
          position.accuracy <= 0 ||
          position.accuracy > _maxCoverageAccuracyMeters) {
        return null;
      }
      if (!_hasValidCoordinates(position) ||
          resolveCoverageCapturedAt(
                position.timestamp,
                clockOffset: clockOffset,
              ) ==
              null) {
        return null;
      }
      return position;
    } catch (_) {
      return null;
    }
  }

  Future<Position> _acquireStaged({
    Duration? overrideTimeout,
    required bool reducedAccuracy,
    required Duration clockOffset,
  }) async {
    _cancelled = false;
    final stages = overrideTimeout != null
        ? <(LocationAccuracy, Duration, bool)>[
            (LocationAccuracy.medium, overrideTimeout, false),
          ]
        : reducedAccuracy
        ? <(LocationAccuracy, Duration, bool)>[
            (LocationAccuracy.medium, _reducedAccuracyQuickTimeout, false),
          ]
        : const <(LocationAccuracy, Duration, bool)>[
            (LocationAccuracy.medium, _stageMediumTimeout, false),
            (LocationAccuracy.high, _stageHighTimeout, false),
            (LocationAccuracy.low, _stageLowFallbackTimeout, true),
          ];

    var sawInaccurateFix = false;
    double? bestInaccurateAccuracy;
    Object? lastTimeoutOrUnavailable;

    for (var i = 0; i < stages.length; i++) {
      if (_cancelled) {
        throw const CoverageBlocked(CoverageStatus.locationRequired);
      }
      final (accuracy, stageTimeout, forceLocationManager) = stages[i];
      try {
        return await _acquireStage(
          timeout: stageTimeout,
          accuracy: accuracy,
          forceLocationManager: forceLocationManager,
          clockOffset: clockOffset,
          onInaccurateFix: (position) {
            sawInaccurateFix = true;
            if (bestInaccurateAccuracy == null ||
                position.accuracy < bestInaccurateAccuracy!) {
              bestInaccurateAccuracy = position.accuracy;
            }
          },
        );
      } on TimeoutException catch (error) {
        lastTimeoutOrUnavailable = error;
        if (_cancelled) {
          throw const CoverageBlocked(CoverageStatus.locationRequired);
        }
        if (kDebugMode) {
          debugPrint(
            '[CoverageLocation] Stage ${i + 1}/${stages.length} ($accuracy, forceLM=$forceLocationManager) timed out after ${stageTimeout.inSeconds}s',
          );
        }
      } on LocationServiceDisabledException {
        if (_cancelled) {
          throw const CoverageBlocked(CoverageStatus.locationRequired);
        }
        final enabled = await isEnabled().catchError((_) => false);
        if (!enabled || forceLocationManager || i == stages.length - 1) {
          rethrow;
        }
        if (kDebugMode) {
          debugPrint(
            '[CoverageLocation] Stage ${i + 1} reported settings error while location is enabled; advancing to next stage',
          );
        }
      }
    }

    if (_cancelled) {
      throw const CoverageBlocked(CoverageStatus.locationRequired);
    }
    if (sawInaccurateFix || reducedAccuracy) {
      if (kDebugMode) {
        debugPrint(
          '[CoverageLocation] Only inaccurate fixes available (best: ${bestInaccurateAccuracy}m, reducedAccuracy: $reducedAccuracy)',
        );
      }
      throw const CoverageBlocked(CoverageStatus.uncertain);
    }
    throw lastTimeoutOrUnavailable ?? TimeoutException('Location deadline');
  }

  Future<Position> _acquireStage({
    required Duration timeout,
    required LocationAccuracy accuracy,
    required bool forceLocationManager,
    required Duration clockOffset,
    required void Function(Position) onInaccurateFix,
  }) async {
    final stopwatch = Stopwatch()..start();
    final result = Completer<Position>();
    StreamSubscription<Position>? subscription;
    Timer? deadline;
    void fail(Object error) {
      if (!result.isCompleted) result.completeError(error);
    }

    _cancelStage = () =>
        fail(const CoverageBlocked(CoverageStatus.locationRequired));
    try {
      subscription = positions(accuracy, forceLocationManager).listen(
        (position) {
          final capturedAt = resolveCoverageCapturedAt(
            position.timestamp,
            clockOffset: clockOffset,
          );
          final coordsAndTimeValid =
              capturedAt != null && _hasValidCoordinates(position);
          if (!coordsAndTimeValid) return;

          if (!position.accuracy.isFinite || position.accuracy <= 0) return;

          if (position.accuracy > _maxCoverageAccuracyMeters) {
            onInaccurateFix(position);
            return;
          }

          if (!result.isCompleted) {
            stopwatch.stop();
            if (kDebugMode) {
              debugPrint(
                '[CoverageLocation] Acquired via stream (accuracy: ${position.accuracy}m, requested: $accuracy, forceLM: $forceLocationManager, duration: ${stopwatch.elapsedMilliseconds}ms)',
              );
            }
            result.complete(position);
          }
        },
        onError: (Object error) => fail(error),
        onDone: () => fail(TimeoutException('Location stream closed')),
      );
      deadline = Timer(
        timeout,
        () => fail(TimeoutException('Location deadline')),
      );
      return await result.future;
    } finally {
      deadline?.cancel();
      _cancelStage = null;
      // Unlike getCurrentPosition's Dart timeout on iOS, cancelling the stream
      // invokes native stopUpdatingLocation. Finish cleanup before returning.
      await subscription?.cancel();
    }
  }

  void cancel() {
    _cancelled = true;
    _cancelStage?.call();
  }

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
  bool _lastReducedAccuracy = false;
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
    _location.cancel();
    cancelOrder();
    _generation = generation;
    _disabledGeneration = null;
    _prompted = false;
    _settingsPending = false;
    _lastReducedAccuracy = false;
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
      if (!_current(decision.generation)) {
        throw const CoverageBlocked(CoverageStatus.sessionEnded);
      }
      if (_orderCancelled) throw const CoverageOrderCancelled();
      if (!decision.allowed && _settingsCanResolve(decision.status)) {
        decision = await _awaitSettingsResolution(decision.generation);
      }
      ensureCurrent(decision);
      _lastOrderSucceeded = true;
      return decision;
    } finally {
      if (_orderCancelled && _status == CoverageStatus.checking) {
        _set(CoverageStatus.idle);
      }
      _orderCancelled = false;
      _orderActive = false;
      _cancelOrderWaiters();
      if (!_disposed) notifyListeners();
    }
  }

  bool _settingsCanResolve(CoverageStatus status) =>
      status == CoverageStatus.locationOff ||
      status == CoverageStatus.deniedForever ||
      status == CoverageStatus.locationRequired ||
      (status == CoverageStatus.uncertain && _lastReducedAccuracy);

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
        completer.complete(decision);
      }
    }

    addListener(onStatus);
    onStatus();
    return completer.future.whenComplete(() {
      removeListener(onStatus);
      if (identical(_orderResolution, completer)) _orderResolution = null;
    });
  }

  void cancelOrder() {
    if (_orderActive) _orderCancelled = true;
    _location.cancel();
    _stopLocationGuidance();
    final resolution = _orderResolution;
    if (resolution != null && !resolution.isCompleted) {
      resolution.completeError(const CoverageOrderCancelled());
    }
  }

  void _cancelOrderWaiters() {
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
      var clockOffset = Duration.zero;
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
        clockOffset = _parseServerClockOffset(error.response?.headers);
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
      var reducedAccuracy = false;
      try {
        reducedAccuracy =
            await _location.locationAccuracy() ==
            LocationAccuracyStatus.reduced;
      } catch (_) {}
      guard();
      _lastReducedAccuracy = reducedAccuracy;

      Future<Position?> readLastKnown() => clockOffset != Duration.zero
          ? _location.lastKnown(clockOffset: clockOffset)
          : _location.lastKnown();

      Future<Position> readCurrent() =>
          (reducedAccuracy || clockOffset != Duration.zero)
          ? _location.current(
              reducedAccuracy: reducedAccuracy,
              clockOffset: clockOffset,
            )
          : _location.current();

      final position = await () async {
        Position? cached;
        try {
          cached = await readLastKnown();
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
          return await readCurrent();
        } on TimeoutException {
          Position? fallback;
          try {
            fallback = await readLastKnown();
          } catch (_) {}
          if (fallback != null) return fallback;
          if (kDebugMode) {
            debugPrint(
              '[CoverageLocation] Stream timeout and no valid cached lastKnown position',
            );
          }
          throw const CoverageBlocked(CoverageStatus.locationRequired);
        } on CoverageBlocked {
          rethrow;
        } on LocationServiceDisabledException {
          rethrow;
        } on PermissionDeniedException {
          rethrow;
        } catch (_) {
          throw const CoverageBlocked(CoverageStatus.locationRequired);
        } finally {
          _stopLocationGuidance();
        }
      }();
      guard();
      if (_orderActive && _orderCancelled) throw const CoverageOrderCancelled();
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
      final capturedAt = resolveCoverageCapturedAt(
        position.timestamp,
        clockOffset: clockOffset,
      );
      if (capturedAt == null || !_hasValidCoordinates(position)) {
        if (kDebugMode) {
          final age = DateTime.now().toUtc().difference(
            position.timestamp.toUtc(),
          );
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
        'capturedAt': capturedAt.toIso8601String(),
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
    } on CoverageOrderCancelled {
      return finish(CoverageStatus.idle);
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
          decision.status != CoverageStatus.deniedForever &&
          !(decision.status == CoverageStatus.uncertain &&
              _lastReducedAccuracy)) {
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
    _stopLocationGuidance();
    _location.cancel();
    _cancelOrderWaiters();
    _storage.sessionInvalidation.removeListener(_location.cancel);
    _storage.removeListener(syncSession);
    super.dispose();
  }
}
