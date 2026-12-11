part of 'coverage_controller.dart';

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
