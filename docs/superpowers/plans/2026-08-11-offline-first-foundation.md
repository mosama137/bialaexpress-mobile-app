# Offline-First Foundation (Phase 1) Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Give both the client and captain apps connectivity awareness, a generic offline cache for last-known data, and reusable network-state placeholder widgets — proven end-to-end on three flagship screens (client history, client order details, captain earnings) — without queueing offline writes.

**Architecture:** A `ConnectivityCubit` singleton (device-level connectivity via `connectivity_plus`) drives a global offline banner and gates actions that need the server. A `CacheStore` singleton wraps the app's existing `SharedPreferences` dependency with a generic JSON-plus-timestamp read/write. The three flagship repositories write to cache on every successful fetch and fall back to it only when a fetch fails *and* the device is offline — never masking a real error while online. `NetworkStateView` and `CachedDataBanner` give every flagship screen the same loading/error/empty/cached visual language.

**Tech Stack:** Flutter, flutter_bloc/Cubit, `connectivity_plus`, existing `shared_preferences` + `injectable`/`get_it` DI, `dio` (existing), `mocktail`/`bloc_test` for tests (already dev dependencies).

## Global Constraints

- Read-only offline support only — no offline write queueing (accept/reject/status/submit/confirm actions stay blocked, not queued, while offline).
- No new storage dependency — cache is built on the existing `SharedPreferences` dependency.
- Connectivity detection is device-level only (`connectivity_plus`) — no reachability ping against the backend.
- Cache is a fallback only on fetch failure while offline; a successful online fetch always wins and is never shadowed by stale cache.
- Scope is exactly 3 flagship screens (client `HistoryCubit`, client `OrderDetailsCubit`, captain `DriverStatsCubit`) plus the shared infra — no other screen is touched.
- All Arabic user-facing strings follow the existing app tone (see current `AppSnackbar`/error message strings for reference — short, direct, RTL).
- Every new/modified file must pass `flutter analyze` with zero issues before its task is committed.

---

### Task 1: `ConnectivityCubit`

**Files:**
- Modify: `pubspec.yaml` (add `connectivity_plus`)
- Create: `lib/core/network/connectivity_cubit.dart`
- Test: `test/core/network/connectivity_cubit_test.dart`

**Interfaces:**
- Produces: `ConnectivityCubit` (`@lazySingleton`, extends `Cubit<ConnectivityState>`), states `ConnectivityOnline` / `ConnectivityOffline` (both `Equatable`, no fields), getter `bool get isOffline => state is ConnectivityOffline`.

- [ ] **Step 1: Add the `connectivity_plus` dependency**

Run: `flutter pub add connectivity_plus`

This resolves and pins a compatible version in `pubspec.yaml`/`pubspec.lock` automatically — do not hand-edit the version.

- [ ] **Step 2: Write the failing test**

```dart
// test/core/network/connectivity_cubit_test.dart
import 'dart:async';
import 'package:bloc_test/bloc_test.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';

void main() {
  group('ConnectivityCubit', () {
    blocTest<ConnectivityCubit, ConnectivityState>(
      'emits ConnectivityOffline when the stream reports none',
      build: () => ConnectivityCubit(
        initial: ConnectivityResult.wifi,
        stream: Stream.fromIterable([
          [ConnectivityResult.none],
        ]),
      ),
      expect: () => [isA<ConnectivityOffline>()],
    );

    blocTest<ConnectivityCubit, ConnectivityState>(
      'emits ConnectivityOnline when the stream reports wifi after none',
      build: () => ConnectivityCubit(
        initial: ConnectivityResult.none,
        stream: Stream.fromIterable([
          [ConnectivityResult.wifi],
        ]),
      ),
      expect: () => [isA<ConnectivityOnline>()],
    );

    test('isOffline reflects state', () {
      final cubit = ConnectivityCubit(
        initial: ConnectivityResult.none,
        stream: const Stream.empty(),
      );
      expect(cubit.isOffline, isTrue);
      cubit.close();
    });
  });
}
```

- [ ] **Step 3: Run test to verify it fails**

Run: `flutter test test/core/network/connectivity_cubit_test.dart`
Expected: FAIL — `connectivity_cubit.dart` doesn't exist yet (compile error).

- [ ] **Step 4: Write the implementation**

```dart
// lib/core/network/connectivity_cubit.dart
import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

sealed class ConnectivityState extends Equatable {
  const ConnectivityState();

  @override
  List<Object?> get props => [];
}

class ConnectivityOnline extends ConnectivityState {
  const ConnectivityOnline();
}

class ConnectivityOffline extends ConnectivityState {
  const ConnectivityOffline();
}

/// Device-level connectivity only (WiFi/cellular/none) — not a real
/// reachability check against the backend. A WiFi network with no real
/// internet (captive portal) will read as online until a request fails.
@lazySingleton
class ConnectivityCubit extends Cubit<ConnectivityState> {
  late final StreamSubscription<List<ConnectivityResult>> _subscription;

  /// [initial]/[stream] are injectable seams for tests — production code
  /// always uses the real `Connectivity()` plugin instance.
  ConnectivityCubit({
    ConnectivityResult? initial,
    Stream<List<ConnectivityResult>>? stream,
  }) : super(_stateFor(initial ?? ConnectivityResult.none)) {
    _subscription = (stream ?? Connectivity().onConnectivityChanged).listen(
      (results) => emit(_stateFor(results.isEmpty ? ConnectivityResult.none : results.first)),
    );
    if (initial == null) {
      Connectivity().checkConnectivity().then(
        (result) => emit(_stateFor(result is List<ConnectivityResult> ? result.first : result as ConnectivityResult)),
      );
    }
  }

  bool get isOffline => state is ConnectivityOffline;

  static ConnectivityState _stateFor(ConnectivityResult result) =>
      result == ConnectivityResult.none ? const ConnectivityOffline() : const ConnectivityOnline();

  @override
  Future<void> close() {
    _subscription.cancel();
    return super.close();
  }
}
```

- [ ] **Step 5: Run test to verify it passes**

Run: `flutter test test/core/network/connectivity_cubit_test.dart`
Expected: PASS (3 tests)

- [ ] **Step 6: Regenerate DI and analyze**

Run: `dart run build_runner build --delete-conflicting-outputs`
Run: `flutter analyze lib/core/network/connectivity_cubit.dart`
Expected: no issues; `injection.config.dart` now registers `ConnectivityCubit`.

- [ ] **Step 7: Commit**

```bash
git add pubspec.yaml pubspec.lock lib/core/network/connectivity_cubit.dart test/core/network/connectivity_cubit_test.dart lib/core/di/injection.config.dart
git commit -m "feat(offline): add ConnectivityCubit for device-level online/offline state"
```

---

### Task 2: Global offline banner

**Files:**
- Create: `lib/core/widgets/offline_banner.dart`
- Modify: `lib/features/customer_layout/presentation/views/customer_layout_screen.dart:69-72`
- Modify: `lib/features/driver_home/presentation/views/driver_layout_screen.dart:44-56`

**Interfaces:**
- Consumes: `ConnectivityCubit` (Task 1) — `getIt<ConnectivityCubit>()`, states `ConnectivityOnline`/`ConnectivityOffline`.
- Produces: `OfflineBanner` widget (no constructor params) — a `const OfflineBanner()` dropped above any screen body.

- [ ] **Step 1: Write the widget**

```dart
// lib/core/widgets/offline_banner.dart
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../di/injection.dart';
import '../network/connectivity_cubit.dart';
import '../theme/app_colors.dart';

/// Slim, non-blocking strip shown at the top of a screen while offline —
/// wrap once per app shell (customer/driver layout) so every route inside
/// gets it automatically, no per-screen wiring.
class OfflineBanner extends StatelessWidget {
  const OfflineBanner({super.key});

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<ConnectivityCubit, ConnectivityState>(
      bloc: getIt<ConnectivityCubit>(),
      builder: (context, state) {
        if (state is! ConnectivityOffline) return const SizedBox.shrink();
        return Container(
          width: double.infinity,
          color: AppColors.error,
          padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 12),
          child: const Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(Icons.wifi_off_rounded, color: AppColors.white, size: 16),
              SizedBox(width: 8),
              Text(
                'لا يوجد اتصال بالإنترنت',
                style: TextStyle(fontFamily: 'Cairo', color: AppColors.white, fontSize: 13, fontWeight: FontWeight.w600),
              ),
            ],
          ),
        );
      },
    );
  }
}
```

- [ ] **Step 2: Wire into `CustomerLayoutScreen`**

In `lib/features/customer_layout/presentation/views/customer_layout_screen.dart`, add the import:

```dart
import '../../../../core/widgets/offline_banner.dart';
```

Change the `body:` (currently lines 69-72):

```dart
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: navigationShell,
      ),
```

to:

```dart
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: Column(
          children: [
            const OfflineBanner(),
            Expanded(child: navigationShell),
          ],
        ),
      ),
```

- [ ] **Step 3: Wire into `DriverLayoutScreen`**

In `lib/features/driver_home/presentation/views/driver_layout_screen.dart`, add the import:

```dart
import '../../../../core/widgets/offline_banner.dart';
```

Change the `body:` (currently lines 44-56, the `BlocListener` wrapping `navigationShell`) so `OfflineBanner` sits above it, inside the same `Directionality`:

```dart
      body: BlocListener<DriverSessionCubit, DriverSessionState>(
        bloc: getIt<DriverSessionCubit>(),
        listenWhen: (previous, current) =>
            current is DriverSessionReady && current.snackbarMessage != null,
        listener: (context, state) {
          final message = (state as DriverSessionReady).snackbarMessage;
          if (message != null) AppSnackbar.error(context, message);
        },
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: Column(
            children: [
              const OfflineBanner(),
              Expanded(child: navigationShell),
            ],
          ),
        ),
      ),
```

- [ ] **Step 4: Analyze**

Run: `flutter analyze lib/core/widgets/offline_banner.dart lib/features/customer_layout/presentation/views/customer_layout_screen.dart lib/features/driver_home/presentation/views/driver_layout_screen.dart`
Expected: no issues.

- [ ] **Step 5: Commit**

```bash
git add lib/core/widgets/offline_banner.dart lib/features/customer_layout/presentation/views/customer_layout_screen.dart lib/features/driver_home/presentation/views/driver_layout_screen.dart
git commit -m "feat(offline): show a global offline banner in both app shells"
```

---

### Task 3: `CacheStore`

**Files:**
- Create: `lib/core/cache/cache_store.dart`
- Test: `test/core/cache/cache_store_test.dart`

**Interfaces:**
- Produces: `CacheStore` (`@lazySingleton`), `class CachedValue<T> { final T value; final DateTime cachedAt; }`, methods:
  - `Future<void> save(String key, Map<String, dynamic> json)`
  - `Future<CachedValue<T>?> read<T>(String key, T Function(Map<String, dynamic>) fromJson)`
  - `Future<DateTime?> cachedAt(String key)`

- [ ] **Step 1: Write the failing test**

```dart
// test/core/cache/cache_store_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/cache_store.dart';

void main() {
  late CacheStore store;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    store = CacheStore(await SharedPreferences.getInstance());
  });

  test('save then read round-trips the value and sets cachedAt', () async {
    await store.save('k', {'a': 1, 'b': 'x'});

    final result = await store.read('k', (json) => json);

    expect(result, isNotNull);
    expect(result!.value, {'a': 1, 'b': 'x'});
    expect(result.cachedAt, isA<DateTime>());
  });

  test('read returns null for a missing key', () async {
    final result = await store.read('missing', (json) => json);
    expect(result, isNull);
  });

  test('cachedAt returns null for a missing key, non-null after save', () async {
    expect(await store.cachedAt('k2'), isNull);
    await store.save('k2', {});
    expect(await store.cachedAt('k2'), isA<DateTime>());
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/cache/cache_store_test.dart`
Expected: FAIL — `cache_store.dart` doesn't exist yet.

- [ ] **Step 3: Write the implementation**

```dart
// lib/core/cache/cache_store.dart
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

  Future<CachedValue<T>?> read<T>(String key, T Function(Map<String, dynamic>) fromJson) async {
    final raw = _prefs.getString('$_prefixKey$key');
    if (raw == null) return null;
    final envelope = jsonDecode(raw);
    if (envelope is! Map<String, dynamic>) return null;
    final data = envelope['data'];
    final cachedAtRaw = envelope['cachedAt'] as String?;
    final cachedAt = cachedAtRaw != null ? DateTime.tryParse(cachedAtRaw) : null;
    if (data is! Map<String, dynamic> || cachedAt == null) return null;
    return CachedValue(fromJson(data), cachedAt);
  }

  Future<DateTime?> cachedAt(String key) async {
    final raw = _prefs.getString('$_prefixKey$key');
    if (raw == null) return null;
    final envelope = jsonDecode(raw);
    if (envelope is! Map<String, dynamic>) return null;
    final cachedAtRaw = envelope['cachedAt'] as String?;
    return cachedAtRaw != null ? DateTime.tryParse(cachedAtRaw) : null;
  }
}
```

Note: `read<T>`'s test above passes `(json) => json` as `fromJson` with `T = Map<String, dynamic>` — this is intentional and matches how the flagship tasks will call it with real model types later.

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/core/cache/cache_store_test.dart`
Expected: PASS (3 tests)

- [ ] **Step 5: Regenerate DI and analyze**

Run: `dart run build_runner build --delete-conflicting-outputs`
Run: `flutter analyze lib/core/cache/cache_store.dart`
Expected: no issues.

- [ ] **Step 6: Commit**

```bash
git add lib/core/cache/cache_store.dart test/core/cache/cache_store_test.dart lib/core/di/injection.config.dart
git commit -m "feat(offline): add generic CacheStore for last-known-value caching"
```

---

### Task 4: Shared `mapDioError` helper

**Files:**
- Create: `lib/core/network/map_dio_error.dart`
- Test: `test/core/network/map_dio_error_test.dart`
- Modify: `lib/features/customer_history/data/repositories/order_repository_impl.dart:1-77`
- Modify: `lib/features/driver_earnings/data/repositories/captain_stats_repository_impl.dart:1-37`

**Interfaces:**
- Produces: `String mapDioError(Object error)` — top-level function.

- [ ] **Step 1: Write the failing test**

```dart
// test/core/network/map_dio_error_test.dart
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/network/map_dio_error.dart';

void main() {
  group('mapDioError', () {
    test('connection error maps to Arabic connectivity message', () {
      final error = DioException(
        requestOptions: RequestOptions(path: '/x'),
        type: DioExceptionType.connectionError,
      );
      expect(mapDioError(error), 'تحقق من اتصال الإنترنت');
    });

    test('connection timeout maps to Arabic connectivity message', () {
      final error = DioException(
        requestOptions: RequestOptions(path: '/x'),
        type: DioExceptionType.connectionTimeout,
      );
      expect(mapDioError(error), 'تحقق من اتصال الإنترنت');
    });

    test('server message is surfaced verbatim when present', () {
      final error = DioException(
        requestOptions: RequestOptions(path: '/x'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(path: '/x'),
          statusCode: 400,
          data: {'success': false, 'message': 'رسالة من السيرفر'},
        ),
      );
      expect(mapDioError(error), 'رسالة من السيرفر');
    });

    test('non-Dio error falls back to generic Arabic message', () {
      expect(mapDioError(Exception('boom')), 'حدث خطأ غير متوقع، حاول مرة أخرى');
    });

    test('Dio error with no server message falls back to generic Arabic message', () {
      final error = DioException(
        requestOptions: RequestOptions(path: '/x'),
        type: DioExceptionType.badResponse,
        response: Response(requestOptions: RequestOptions(path: '/x'), statusCode: 500, data: null),
      );
      expect(mapDioError(error), 'حدث خطأ غير متوقع، حاول مرة أخرى');
    });
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/core/network/map_dio_error_test.dart`
Expected: FAIL — `map_dio_error.dart` doesn't exist yet.

- [ ] **Step 3: Write the implementation**

```dart
// lib/core/network/map_dio_error.dart
import 'package:dio/dio.dart';

/// Shared Dio-exception-to-Arabic-message mapping, previously duplicated
/// (near-identically) across several repositories' private `_mapError`
/// methods. Only the two flagship repositories are rewired to use this in
/// this change — the rest keep their own copies until a follow-up touches
/// them.
String mapDioError(Object error) {
  if (error is DioException) {
    if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return 'تحقق من اتصال الإنترنت';
    }
    final data = error.response?.data;
    final serverMessage = data is Map ? data['message'] as String? : null;
    if (serverMessage != null) return serverMessage;
  }
  return 'حدث خطأ غير متوقع، حاول مرة أخرى';
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/core/network/map_dio_error_test.dart`
Expected: PASS (5 tests)

- [ ] **Step 5: Rewire `order_repository_impl.dart`**

In `lib/features/customer_history/data/repositories/order_repository_impl.dart`, add the import:

```dart
import '../../../../core/network/map_dio_error.dart';
```

Replace every `_mapError(e)` call with `mapDioError(e)`, and delete the private `_mapError` method (lines 61-77) — but keep the `UNAVAILABLE_CAPTAINS` special case that lives inside it today, moved inline where it's actually used (`createOrder`):

```dart
  @override
  Future<Result<int>> createOrder(Map<String, dynamic> body) async {
    try {
      return Success(await _remote.createOrder(body));
    } catch (e) {
      if (e is DioException) {
        final data = e.response?.data;
        if (data is Map && data['error'] == 'UNAVAILABLE_CAPTAINS') {
          return Failure(CreateOrderUseCase.noCaptainsMessage);
        }
      }
      return Failure(mapDioError(e));
    }
  }
```

Every other method (`listOrders`, `cancelOrder`, `hasAvailableCaptains`, `checkPromoCode`) just changes `_mapError(e)` to `mapDioError(e)` in their `catch` blocks — no other change yet (cache integration is Task 7).

- [ ] **Step 6: Rewire `captain_stats_repository_impl.dart`**

In `lib/features/driver_earnings/data/repositories/captain_stats_repository_impl.dart`, add the import:

```dart
import '../../../../core/network/map_dio_error.dart';
```

Change `return Failure(_mapError(e));` to `return Failure(mapDioError(e));` and delete the private `_mapError` method (lines 23-36).

- [ ] **Step 7: Analyze**

Run: `flutter analyze lib/core/network/map_dio_error.dart lib/features/customer_history/data/repositories/order_repository_impl.dart lib/features/driver_earnings/data/repositories/captain_stats_repository_impl.dart`
Expected: no issues.

- [ ] **Step 8: Commit**

```bash
git add lib/core/network/map_dio_error.dart test/core/network/map_dio_error_test.dart lib/features/customer_history/data/repositories/order_repository_impl.dart lib/features/driver_earnings/data/repositories/captain_stats_repository_impl.dart
git commit -m "refactor(offline): extract shared mapDioError, dedupe 2 repositories"
```

---

### Task 5: `NetworkStateView` and `CachedDataBanner`

**Files:**
- Create: `lib/core/widgets/network_state_view.dart`
- Create: `lib/core/widgets/cached_data_banner.dart`

**Interfaces:**
- Produces:
  - `enum NetworkViewKind { loading, error, empty }`
  - `NetworkStateView({required NetworkViewKind kind, String? message, VoidCallback? onRetry})` — full-area replacement widget for a screen/section that has nothing else to show.
  - `CachedDataBanner({required DateTime cachedAt, VoidCallback? onRetry})` — compact banner meant to sit *above* real (cached) content, not replace it.

- [ ] **Step 1: Write `NetworkStateView`**

```dart
// lib/core/widgets/network_state_view.dart
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

enum NetworkViewKind { loading, error, empty }

/// Full-area loading/error/empty placeholder — one consistent look across
/// both apps, replacing the ad-hoc Text/Column states each screen used to
/// roll on its own. For "there IS cached data to show, just flag it as
/// stale", use [CachedDataBanner] above the real content instead — this
/// widget is for when there's nothing else to render.
class NetworkStateView extends StatelessWidget {
  final NetworkViewKind kind;
  final String? message;
  final VoidCallback? onRetry;

  const NetworkStateView({super.key, required this.kind, this.message, this.onRetry});

  @override
  Widget build(BuildContext context) {
    if (kind == NetworkViewKind.loading) {
      return const Center(
        child: CircularProgressIndicator(valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary)),
      );
    }

    final icon = switch (kind) {
      NetworkViewKind.error => Icons.error_outline_rounded,
      NetworkViewKind.empty => Icons.inbox_outlined,
      NetworkViewKind.loading => Icons.hourglass_empty_rounded, // unreachable, handled above
    };
    final color = kind == NetworkViewKind.error ? AppColors.error : AppColors.textSecondary;

    return Center(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 48, color: color),
            const SizedBox(height: 12),
            Text(
              message ?? (kind == NetworkViewKind.error ? 'حدث خطأ غير متوقع' : 'لا توجد بيانات'),
              textAlign: TextAlign.center,
              style: TextStyle(fontFamily: 'Cairo', fontSize: 15, color: color),
            ),
            if (onRetry != null) ...[
              const SizedBox(height: 16),
              ElevatedButton(
                onPressed: onRetry,
                style: ElevatedButton.styleFrom(backgroundColor: AppColors.primary),
                child: const Text('إعادة المحاولة', style: TextStyle(fontFamily: 'Cairo', color: AppColors.white)),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
```

- [ ] **Step 2: Write `CachedDataBanner`**

```dart
// lib/core/widgets/cached_data_banner.dart
import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Compact banner meant to sit above still-visible cached content
/// (a list, a detail card) to flag it as possibly stale — unlike
/// [NetworkStateView], this never replaces the content underneath it.
class CachedDataBanner extends StatelessWidget {
  final DateTime cachedAt;
  final VoidCallback? onRetry;

  const CachedDataBanner({super.key, required this.cachedAt, this.onRetry});

  String _formatTime(DateTime dt) {
    String two(int n) => n.toString().padLeft(2, '0');
    return '${two(dt.hour)}:${two(dt.minute)}';
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.fromLTRB(16, 8, 16, 0),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.history_rounded, size: 16, color: AppColors.textSecondary),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'بيانات محفوظة، آخر تحديث ${_formatTime(cachedAt)}',
              style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, color: AppColors.textSecondary),
            ),
          ),
          if (onRetry != null)
            IconButton(
              icon: const Icon(Icons.refresh_rounded, size: 18, color: AppColors.primaryDark),
              onPressed: onRetry,
              tooltip: 'إعادة المحاولة',
            ),
        ],
      ),
    );
  }
}
```

- [ ] **Step 3: Analyze**

Run: `flutter analyze lib/core/widgets/network_state_view.dart lib/core/widgets/cached_data_banner.dart`
Expected: no issues.

- [ ] **Step 4: Commit**

```bash
git add lib/core/widgets/network_state_view.dart lib/core/widgets/cached_data_banner.dart
git commit -m "feat(offline): add reusable NetworkStateView and CachedDataBanner widgets"
```

---

### Task 6: `RemoteOrderSummary` JSON round-trip

**Files:**
- Modify: `lib/features/customer_history/domain/entities/remote_order_summary.dart:1-59`
- Test: `test/features/customer_history/remote_order_summary_test.dart`

**Interfaces:**
- Produces: `RemoteOrderSummary.toJson()` and `RemoteOrderSummary.fromJson(Map<String, dynamic>)` — needed so the history cache (Task 7) can serialize/deserialize the exact entity both `HistoryCubit` and `OrderDetailsCubit` already consume via `.toHistoryOrder()`.

- [ ] **Step 1: Write the failing test**

```dart
// test/features/customer_history/remote_order_summary_test.dart
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';

void main() {
  test('toJson then fromJson round-trips an equal entity', () {
    final original = RemoteOrderSummary(
      id: 1,
      formattedOrderId: '#SHP-1',
      type: 'SHIPPING',
      status: 'PENDING',
      deliveryCost: 35.5,
      address: null,
      from: 'بيلا',
      to: 'الجرايدة',
      receiverPhone: '01000000000',
      receiverName: 'محمد',
      notes: 'ملاحظة',
      createdAt: DateTime.utc(2026, 8, 11, 10, 30),
    );

    final decoded = RemoteOrderSummary.fromJson(original.toJson());

    expect(decoded, original);
  });
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/customer_history/remote_order_summary_test.dart`
Expected: FAIL — `toJson`/`fromJson` don't exist yet.

- [ ] **Step 3: Add the methods**

In `lib/features/customer_history/domain/entities/remote_order_summary.dart`, add inside the `RemoteOrderSummary` class (after the constructor, before `toHistoryOrder()`):

```dart
  Map<String, dynamic> toJson() => {
        'id': id,
        'formattedOrderId': formattedOrderId,
        'type': type,
        'status': status,
        'deliveryCost': deliveryCost,
        'address': address,
        'from': from,
        'to': to,
        'receiverPhone': receiverPhone,
        'receiverName': receiverName,
        'notes': notes,
        'createdAt': createdAt.toIso8601String(),
      };

  factory RemoteOrderSummary.fromJson(Map<String, dynamic> json) => RemoteOrderSummary(
        id: json['id'] as int,
        formattedOrderId: json['formattedOrderId'] as String,
        type: json['type'] as String,
        status: json['status'] as String,
        deliveryCost: (json['deliveryCost'] as num).toDouble(),
        address: json['address'] as String?,
        from: json['from'] as String?,
        to: json['to'] as String?,
        receiverPhone: json['receiverPhone'] as String,
        receiverName: json['receiverName'] as String,
        notes: json['notes'] as String?,
        createdAt: DateTime.parse(json['createdAt'] as String),
      );
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/features/customer_history/remote_order_summary_test.dart`
Expected: PASS

- [ ] **Step 5: Analyze**

Run: `flutter analyze lib/features/customer_history/domain/entities/remote_order_summary.dart`
Expected: no issues.

- [ ] **Step 6: Commit**

```bash
git add lib/features/customer_history/domain/entities/remote_order_summary.dart test/features/customer_history/remote_order_summary_test.dart
git commit -m "feat(offline): add JSON round-trip to RemoteOrderSummary for caching"
```

---

### Task 7: Offline cache in `OrderRepositoryImpl.listOrders`

**Files:**
- Modify: `lib/features/customer_history/data/repositories/order_repository_impl.dart` (from Task 4's state)
- Test: `test/features/customer_history/data/repositories/order_repository_impl_test.dart`

**Interfaces:**
- Consumes: `CacheStore` (Task 3) — `save(String, Map)`, `read<T>(String, T Function(Map))`; `ConnectivityCubit` (Task 1) — `isOffline`; `RemoteOrderSummary.toJson`/`.fromJson` (Task 6).
- Produces: `OrderRepositoryImpl(OrderRemoteDataSource, CacheStore, ConnectivityCubit)` — constructor signature changes (2 new params). Cache key constant `OrderRepositoryImpl.historyCacheKey = 'history_orders'` (public `static const`, so `OrderDetailsCubit` and `DriverStatsCubit`'s equivalents — see Task 9 — read the *same* key without duplicating the string).

- [ ] **Step 1: Write the failing tests**

```dart
// test/features/customer_history/data/repositories/order_repository_impl_test.dart
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/cache_store.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/features/customer_history/data/datasources/order_remote_datasource.dart';
import 'package:tawseel/features/customer_history/data/models/order_summary_model.dart';
import 'package:tawseel/features/customer_history/data/repositories/order_repository_impl.dart';
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';

class MockOrderRemoteDataSource extends Mock implements OrderRemoteDataSource {}

class FakeOrderListResponse {}

OrderSummaryModel _model(int id) => OrderSummaryModel(
      id: id,
      formattedOrderId: '#SHP-$id',
      type: 'SHIPPING',
      status: 'PENDING',
      deliveryCost: 10,
      address: null,
      from: 'a',
      to: 'b',
      receiverPhone: '01000000000',
      receiverName: 'محمد',
      notes: null,
      createdAt: DateTime.utc(2026, 8, 11),
    );

void main() {
  late MockOrderRemoteDataSource remote;
  late CacheStore cache;
  late OrderRepositoryImpl repository;

  setUp(() async {
    remote = MockOrderRemoteDataSource();
    SharedPreferences.setMockInitialValues({});
    cache = CacheStore(await SharedPreferences.getInstance());
  });

  test('success on page 1 writes to cache and returns fresh data', () async {
    when(() => remote.listOrders(page: 1, limit: 20))
        .thenAnswer((_) async => OrderListResponseModel(orders: [_model(1)], pagination: null));
    final connectivity = ConnectivityCubit(initial: ConnectivityResult.wifi, stream: const Stream.empty());
    repository = OrderRepositoryImpl(remote, cache, connectivity);

    final result = await repository.listOrders(page: 1, limit: 20);

    expect(result, isA<Success<List<RemoteOrderSummary>>>());
    final cached = await cache.read(OrderRepositoryImpl.historyCacheKey, (j) => j);
    expect(cached, isNotNull);
    connectivity.close();
  });

  test('failure while online returns Failure, does not read cache', () async {
    when(() => remote.listOrders(page: 1, limit: 20)).thenThrow(
      DioException(requestOptions: RequestOptions(path: '/x'), type: DioExceptionType.badResponse),
    );
    final connectivity = ConnectivityCubit(initial: ConnectivityResult.wifi, stream: const Stream.empty());
    repository = OrderRepositoryImpl(remote, cache, connectivity);

    final result = await repository.listOrders(page: 1, limit: 20);

    expect(result, isA<Failure<List<RemoteOrderSummary>>>());
    connectivity.close();
  });

  test('failure while offline with a warm cache returns the cached Success', () async {
    await cache.save(OrderRepositoryImpl.historyCacheKey, {
      'orders': [_model(7).toEntity().toJson()],
    });
    when(() => remote.listOrders(page: 1, limit: 20)).thenThrow(
      DioException(requestOptions: RequestOptions(path: '/x'), type: DioExceptionType.connectionError),
    );
    final connectivity = ConnectivityCubit(initial: ConnectivityResult.none, stream: const Stream.empty());
    repository = OrderRepositoryImpl(remote, cache, connectivity);

    final result = await repository.listOrders(page: 1, limit: 20);

    expect(result, isA<Success<List<RemoteOrderSummary>>>());
    expect((result as Success).data.single.id, 7);
    connectivity.close();
  });

  test('failure while offline with no cache returns Failure', () async {
    when(() => remote.listOrders(page: 1, limit: 20)).thenThrow(
      DioException(requestOptions: RequestOptions(path: '/x'), type: DioExceptionType.connectionError),
    );
    final connectivity = ConnectivityCubit(initial: ConnectivityResult.none, stream: const Stream.empty());
    repository = OrderRepositoryImpl(remote, cache, connectivity);

    final result = await repository.listOrders(page: 1, limit: 20);

    expect(result, isA<Failure<List<RemoteOrderSummary>>>());
    connectivity.close();
  });

  test('page 2 success does not overwrite the page-1 cache', () async {
    await cache.save(OrderRepositoryImpl.historyCacheKey, {
      'orders': [_model(1).toEntity().toJson()],
    });
    when(() => remote.listOrders(page: 2, limit: 20))
        .thenAnswer((_) async => OrderListResponseModel(orders: [_model(2)], pagination: null));
    final connectivity = ConnectivityCubit(initial: ConnectivityResult.wifi, stream: const Stream.empty());
    repository = OrderRepositoryImpl(remote, cache, connectivity);

    await repository.listOrders(page: 2, limit: 20);

    final cached = await cache.read(OrderRepositoryImpl.historyCacheKey, (j) => j);
    expect((cached!.value['orders'] as List).single['id'], 1);
    connectivity.close();
  });
}
```

If `OrderListResponseModel` (the datasource's raw response wrapper) isn't the actual type name — check `lib/features/customer_history/data/datasources/order_remote_datasource.dart` for the exact class `listOrders` returns and match it in the test; do not guess if it differs from the name used here.

- [ ] **Step 2: Run tests to verify they fail**

Run: `flutter test test/features/customer_history/data/repositories/order_repository_impl_test.dart`
Expected: FAIL — constructor signature mismatch (`OrderRepositoryImpl` doesn't take `CacheStore`/`ConnectivityCubit` yet).

- [ ] **Step 3: Update the implementation**

Full new content for `lib/features/customer_history/data/repositories/order_repository_impl.dart`:

```dart
import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/cache/cache_store.dart';
import '../../../../core/network/connectivity_cubit.dart';
import '../../../../core/network/map_dio_error.dart';
import '../../../../core/network/result.dart';
import '../../domain/entities/remote_order_summary.dart';
import '../../domain/repositories/order_repository.dart';
import '../../domain/usecases/create_order_usecase.dart';
import '../datasources/order_remote_datasource.dart';

@LazySingleton(as: OrderRepository)
class OrderRepositoryImpl implements OrderRepository {
  final OrderRemoteDataSource _remote;
  final CacheStore _cache;
  final ConnectivityCubit _connectivity;
  OrderRepositoryImpl(this._remote, this._cache, this._connectivity);

  /// Public so OrderDetailsCubit/DriverStatsCubit-equivalent read paths for
  /// the same underlying list (see plan Task 9) use the identical key
  /// instead of duplicating the string.
  static const historyCacheKey = 'history_orders';

  @override
  Future<Result<int>> createOrder(Map<String, dynamic> body) async {
    try {
      return Success(await _remote.createOrder(body));
    } catch (e) {
      if (e is DioException) {
        final data = e.response?.data;
        if (data is Map && data['error'] == 'UNAVAILABLE_CAPTAINS') {
          return Failure(CreateOrderUseCase.noCaptainsMessage);
        }
      }
      return Failure(mapDioError(e));
    }
  }

  @override
  Future<Result<List<RemoteOrderSummary>>> listOrders({int page = 1, int limit = 20}) async {
    try {
      final response = await _remote.listOrders(page: page, limit: limit);
      final entities = response.orders.map((o) => o.toEntity()).toList();
      // Only page 1 is cached — it's the only page relevant to "show
      // something while offline" (pagination itself is blocked offline by
      // the cubit, see Task 8), and caching every page would otherwise let
      // a later page's fetch silently overwrite the full page-1 snapshot.
      if (page == 1) {
        await _cache.save(historyCacheKey, {'orders': entities.map((e) => e.toJson()).toList()});
      }
      return Success(entities);
    } catch (e) {
      if (page == 1 && _connectivity.isOffline) {
        final cached = await _cache.read(historyCacheKey, (json) => json);
        if (cached != null) {
          final orders = (cached.value['orders'] as List)
              .cast<Map<String, dynamic>>()
              .map(RemoteOrderSummary.fromJson)
              .toList();
          return Success(orders);
        }
      }
      return Failure(mapDioError(e));
    }
  }

  @override
  Future<Result<void>> cancelOrder(int orderId) async {
    try {
      await _remote.cancelOrder(orderId);
      return const Success(null);
    } catch (e) {
      return Failure(mapDioError(e));
    }
  }

  @override
  Future<Result<bool>> hasAvailableCaptains() async {
    try {
      return Success(await _remote.hasAvailableCaptains());
    } catch (e) {
      return Failure(mapDioError(e));
    }
  }

  @override
  Future<Result<bool>> checkPromoCode(String promoCode) async {
    try {
      return Success(await _remote.checkPromoCode(promoCode));
    } catch (e) {
      return Failure(mapDioError(e));
    }
  }
}
```

- [ ] **Step 4: Run tests to verify they pass**

Run: `flutter test test/features/customer_history/data/repositories/order_repository_impl_test.dart`
Expected: PASS (5 tests)

- [ ] **Step 5: Regenerate DI and analyze**

Run: `dart run build_runner build --delete-conflicting-outputs`
Run: `flutter analyze lib/features/customer_history/data/repositories/order_repository_impl.dart`
Expected: no issues.

- [ ] **Step 6: Commit**

```bash
git add lib/features/customer_history/data/repositories/order_repository_impl.dart test/features/customer_history/data/repositories/order_repository_impl_test.dart lib/core/di/injection.config.dart
git commit -m "feat(offline): cache order history page 1, serve it when offline"
```

---

### Task 8: `HistoryCubit`/`HistoryScreen` — offline UI

Because Task 7 makes `OrderRepositoryImpl.listOrders` transparently return cached data as a `Success` when offline, `HistoryCubit.loadHistory()`'s existing `Success` branch already receives it unchanged. This task only adds: (a) surfacing a `cachedAt` timestamp on the state so the UI can show `CachedDataBanner`, (b) blocking `loadMore`/`cancelOrder` while offline (both need a live request; page-1-only caching means `loadMore` has nothing to fall back to), and (c) swapping the screen's ad-hoc loading/error states for `NetworkStateView`.

**Files:**
- Modify: `lib/features/customer_history/presentation/cubit/history_state.dart:1-60`
- Modify: `lib/features/customer_history/presentation/cubit/history_cubit.dart:1-91`
- Modify: `lib/features/customer_history/presentation/views/history_screen.dart`
- Test: `test/features/customer_history/presentation/cubit/history_cubit_test.dart`

**Interfaces:**
- Consumes: `ConnectivityCubit.isOffline` (Task 1), `CacheStore.cachedAt(String)` (Task 3), `OrderRepositoryImpl.historyCacheKey` (Task 7), `NetworkStateView`/`CachedDataBanner` (Task 5).
- Produces: `HistorySuccess.cachedAt` (new nullable `DateTime?` field).

- [ ] **Step 1: Add `cachedAt` to `HistorySuccess`**

In `lib/features/customer_history/presentation/cubit/history_state.dart`, change the `HistorySuccess` class:

```dart
class HistorySuccess extends HistoryState {
  final List<HistoryOrder> orders;
  final bool hasMore;
  final bool isLoadingMore;
  final DateTime? cachedAt;

  /// One-shot snackbar message (e.g. a cancel attempt that failed because the
  /// order already moved past a cancellable state). [snackbarToken] changes
  /// on every new message so `BlocListener` always fires, even for repeats.
  final String? snackbarMessage;
  final int snackbarToken;

  const HistorySuccess(
    this.orders, {
    this.hasMore = false,
    this.isLoadingMore = false,
    this.cachedAt,
    this.snackbarMessage,
    this.snackbarToken = 0,
  });

  HistorySuccess copyWith({
    List<HistoryOrder>? orders,
    bool? hasMore,
    bool? isLoadingMore,
    DateTime? cachedAt,
    String? snackbarMessage,
  }) {
    return HistorySuccess(
      orders ?? this.orders,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      cachedAt: cachedAt ?? this.cachedAt,
      snackbarMessage: snackbarMessage,
      snackbarToken: snackbarMessage != null ? snackbarToken + 1 : snackbarToken,
    );
  }

  @override
  List<Object?> get props => [orders, hasMore, isLoadingMore, cachedAt, snackbarToken];
}
```

- [ ] **Step 2: Write the failing cubit tests**

```dart
// test/features/customer_history/presentation/cubit/history_cubit_test.dart
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/cache_store.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/features/customer_history/data/repositories/order_repository_impl.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';
import 'package:tawseel/features/customer_history/domain/usecases/cancel_order_usecase.dart';
import 'package:tawseel/features/customer_history/domain/usecases/list_orders_usecase.dart';
import 'package:tawseel/features/customer_history/presentation/cubit/history_cubit.dart';
import 'package:tawseel/features/customer_history/presentation/cubit/history_state.dart';

class MockListOrdersUseCase extends Mock implements ListOrdersUseCase {}

class MockCancelOrderUseCase extends Mock implements CancelOrderUseCase {}

RemoteOrderSummary _summary(int id) => RemoteOrderSummary(
      id: id,
      formattedOrderId: '#SHP-$id',
      type: 'SHIPPING',
      status: 'PENDING',
      deliveryCost: 10,
      address: null,
      from: 'a',
      to: 'b',
      receiverPhone: '01000000000',
      receiverName: 'م',
      notes: null,
      createdAt: DateTime.utc(2026, 8, 11),
    );

void main() {
  late MockListOrdersUseCase listOrders;
  late MockCancelOrderUseCase cancelOrder;
  late OrdersHistoryStore store;
  late CacheStore cache;
  late ConnectivityCubit connectivity;

  setUp(() async {
    listOrders = MockListOrdersUseCase();
    cancelOrder = MockCancelOrderUseCase();
    store = OrdersHistoryStore();
    SharedPreferences.setMockInitialValues({});
    cache = CacheStore(await SharedPreferences.getInstance());
  });

  blocTest<HistoryCubit, HistoryState>(
    'loadHistory while online sets cachedAt to null',
    setUp: () {
      connectivity = ConnectivityCubit(initial: ConnectivityResult.wifi, stream: const Stream.empty());
      when(() => listOrders.call(page: 1, limit: 20)).thenAnswer((_) async => Success([_summary(1)]));
    },
    build: () => HistoryCubit(listOrders, cancelOrder, store, cache, connectivity),
    act: (cubit) => cubit.loadHistory(),
    expect: () => [
      isA<HistoryLoading>(),
      isA<HistorySuccess>().having((s) => s.cachedAt, 'cachedAt', isNull),
    ],
    tearDown: () => connectivity.close(),
  );

  blocTest<HistoryCubit, HistoryState>(
    'loadHistory while offline with a warm cache sets cachedAt to the cache timestamp',
    setUp: () async {
      connectivity = ConnectivityCubit(initial: ConnectivityResult.none, stream: const Stream.empty());
      await cache.save(OrderRepositoryImpl.historyCacheKey, {});
      when(() => listOrders.call(page: 1, limit: 20)).thenAnswer((_) async => Success([_summary(1)]));
    },
    build: () => HistoryCubit(listOrders, cancelOrder, store, cache, connectivity),
    act: (cubit) => cubit.loadHistory(),
    expect: () => [
      isA<HistoryLoading>(),
      isA<HistorySuccess>().having((s) => s.cachedAt, 'cachedAt', isNotNull),
    ],
    tearDown: () => connectivity.close(),
  );

  blocTest<HistoryCubit, HistoryState>(
    'loadMore while offline is a no-op',
    setUp: () {
      connectivity = ConnectivityCubit(initial: ConnectivityResult.none, stream: const Stream.empty());
    },
    build: () => HistoryCubit(listOrders, cancelOrder, store, cache, connectivity),
    seed: () => HistorySuccess([_summary(1)], hasMore: true),
    act: (cubit) => cubit.loadMore(),
    expect: () => [],
    verify: (_) => verifyNever(() => listOrders.call(page: any(named: 'page'), limit: any(named: 'limit'))),
    tearDown: () => connectivity.close(),
  );
}
```

If `ConnectivityResult` needs an explicit import (`package:connectivity_plus/connectivity_plus.dart`) — add it; the existing flagship tests in Tasks 1/7 already import it the same way.

- [ ] **Step 3: Run tests to verify they fail**

Run: `flutter test test/features/customer_history/presentation/cubit/history_cubit_test.dart`
Expected: FAIL — constructor signature mismatch.

- [ ] **Step 4: Update `HistoryCubit`**

Full new content for `lib/features/customer_history/presentation/cubit/history_cubit.dart`:

```dart
import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/cache/cache_store.dart';
import '../../../../core/network/connectivity_cubit.dart';
import '../../../../core/network/result.dart';
import '../../data/orders_history_store.dart';
import '../../data/repositories/order_repository_impl.dart';
import '../../domain/usecases/cancel_order_usecase.dart';
import '../../domain/usecases/list_orders_usecase.dart';
import 'history_state.dart';

const _pageLimit = 20;

@injectable
class HistoryCubit extends Cubit<HistoryState> {
  final ListOrdersUseCase _listOrdersUseCase;
  final CancelOrderUseCase _cancelOrderUseCase;
  final OrdersHistoryStore _store;
  final CacheStore _cache;
  final ConnectivityCubit _connectivity;
  late final StreamSubscription<void> _sub;

  int _page = 1;

  HistoryCubit(
    this._listOrdersUseCase,
    this._cancelOrderUseCase,
    this._store,
    this._cache,
    this._connectivity,
  ) : super(HistoryInitial()) {
    _sub = _store.onOrderCreated.listen((_) => loadHistory());
  }

  /// Loads (or reloads, e.g. on pull-to-refresh) the first page.
  Future<void> loadHistory() async {
    emit(HistoryLoading());
    _page = 1;
    final result = await _listOrdersUseCase.call(page: _page, limit: _pageLimit);
    switch (result) {
      case Success(data: final summaries):
        final orders = summaries
            .map((s) => s.toHistoryOrder().copyWith(details: _store.detailFor(s.id)?.details))
            .toList();
        // A page-1 Success while offline came from the repository's cache
        // fallback (Task 7) — surface when it was cached so the UI can flag
        // it, instead of presenting it as indistinguishable from fresh data.
        final cachedAt = _connectivity.isOffline
            ? await _cache.cachedAt(OrderRepositoryImpl.historyCacheKey)
            : null;
        emit(HistorySuccess(orders, hasMore: summaries.length == _pageLimit, cachedAt: cachedAt));
      case Failure(message: final message):
        emit(HistoryError(message));
    }
  }

  /// Fetches the next page and appends it, for infinite scroll. Blocked
  /// offline — only page 1 is cached (see Task 7), so there is nothing to
  /// serve for a further page without a live request.
  Future<void> loadMore() async {
    final current = state;
    if (current is! HistorySuccess || !current.hasMore || current.isLoadingMore) return;
    if (_connectivity.isOffline) return;

    emit(current.copyWith(isLoadingMore: true));
    final nextPage = _page + 1;
    final result = await _listOrdersUseCase.call(page: nextPage, limit: _pageLimit);
    switch (result) {
      case Success(data: final summaries):
        _page = nextPage;
        final newOrders = summaries
            .map((s) => s.toHistoryOrder().copyWith(details: _store.detailFor(s.id)?.details))
            .toList();
        emit(HistorySuccess(
          [...current.orders, ...newOrders],
          hasMore: summaries.length == _pageLimit,
          isLoadingMore: false,
        ));
      case Failure():
        emit(current.copyWith(isLoadingMore: false));
    }
  }

  /// Blocked offline — cancelling is a write the backend must apply live,
  /// not something a cached snapshot can reflect.
  Future<void> cancelOrder(String orderId) async {
    if (_connectivity.isOffline) {
      final current = state;
      if (current is HistorySuccess) {
        emit(current.copyWith(snackbarMessage: 'لا يوجد اتصال بالإنترنت'));
      }
      return;
    }

    final result = await _cancelOrderUseCase.call(int.parse(orderId));
    switch (result) {
      case Success():
        // Notifies HomeCubit too (same stream) — otherwise its "recent
        // activity" list keeps showing the pre-cancel status, since it
        // only reloads on new-order-created, not on other status changes.
        _store.notifyOrdersChanged();
      case Failure(message: final message):
        // A cancel can fail because the order already moved past a
        // cancellable state (e.g. a captain accepted it moments earlier) —
        // don't wipe the whole list with a full error screen for that.
        // Show it as a snackbar and reload so the list reflects reality.
        final current = state;
        if (current is HistorySuccess) {
          emit(current.copyWith(snackbarMessage: message));
        }
        await loadHistory();
    }
  }

  @override
  Future<void> close() {
    _sub.cancel();
    return super.close();
  }
}
```

- [ ] **Step 5: Run tests to verify they pass**

Run: `flutter test test/features/customer_history/presentation/cubit/history_cubit_test.dart`
Expected: PASS (3 tests)

- [ ] **Step 6: Update `HistoryScreen`**

In `lib/features/customer_history/presentation/views/history_screen.dart`:

Add imports:

```dart
import '../../../../core/widgets/cached_data_banner.dart';
import '../../../../core/widgets/network_state_view.dart';
```

Replace the `if (state is HistoryLoading) { ... }` block (lines 70-77) with:

```dart
                if (state is HistoryLoading) {
                  return const NetworkStateView(kind: NetworkViewKind.loading);
```

Replace the `else if (state is HistoryError) { ... }` block (lines 299-320) with:

```dart
                } else if (state is HistoryError) {
                  return NetworkStateView(
                    kind: NetworkViewKind.error,
                    message: state.message,
                    onRetry: () => context.read<HistoryCubit>().loadHistory(),
                  );
```

In the `HistorySuccess` branch, right after `final orders = state.orders;` (line 79), insert the cached banner ahead of both the empty-list and non-empty-list return paths by wrapping the existing `RefreshIndicator` returns in a `Column`. Change:

```dart
                } else if (state is HistorySuccess) {
                  final orders = state.orders;
                  if (orders.isEmpty) {
                    return RefreshIndicator(
```

to:

```dart
                } else if (state is HistorySuccess) {
                  final orders = state.orders;
                  final cachedBanner = state.cachedAt != null
                      ? CachedDataBanner(
                          cachedAt: state.cachedAt!,
                          onRetry: () => context.read<HistoryCubit>().loadHistory(),
                        )
                      : null;
                  if (orders.isEmpty) {
                    return Column(
                      children: [
                        if (cachedBanner != null) cachedBanner,
                        Expanded(child: RefreshIndicator(
```

...and close the two new wrappers at the end of that branch (after the existing empty-state `ListView`'s closing and before the next `return RefreshIndicator(` for the non-empty case, then again after the non-empty `ListView.builder`'s closing). Concretely, the empty-state return becomes:

```dart
                  if (orders.isEmpty) {
                    return Column(
                      children: [
                        if (cachedBanner != null) cachedBanner,
                        Expanded(
                          child: RefreshIndicator(
                            color: AppColors.primary,
                            onRefresh: () => context.read<HistoryCubit>().loadHistory(),
                            child: ListView(
                              physics: const AlwaysScrollableScrollPhysics(),
                              children: const [
                                SizedBox(height: 200),
                                Center(
                                  child: Text(
                                    'لا توجد طلبات سابقة في السجل',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 16,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ],
                    );
                  }
                  return Column(
                    children: [
                      if (cachedBanner != null) cachedBanner,
                      Expanded(
                        child: RefreshIndicator(
                          color: AppColors.primary,
                          onRefresh: () => context.read<HistoryCubit>().loadHistory(),
                          child: ListView.builder(
```

...and the non-empty `ListView.builder(...)` block keeps its existing body (controller/physics/padding/itemCount/itemBuilder, unchanged) but gains two closing wrappers (`)` for `RefreshIndicator`, then `),` for `Expanded`, then `],\n);` for the `Column`) where it previously just closed the single `RefreshIndicator(...)`.

- [ ] **Step 7: Analyze**

Run: `flutter analyze lib/features/customer_history`
Expected: no issues. Fix any bracket-matching mistakes from the manual restructure in Step 6 before moving on — re-read the full file after editing to confirm it parses.

- [ ] **Step 8: Regenerate DI**

Run: `dart run build_runner build --delete-conflicting-outputs`

- [ ] **Step 9: Commit**

```bash
git add lib/features/customer_history test/features/customer_history/presentation/cubit/history_cubit_test.dart lib/core/di/injection.config.dart
git commit -m "feat(offline): show cached history + block loadMore/cancel while offline"
```

---

### Task 9: `OrderDetailsCubit`/`order_details_screen.dart` — offline UI

Same transparency as Task 8: `OrderDetailsCubit` already calls `ListOrdersUseCase` → `OrderRepositoryImpl.listOrders(page: 1, limit: 20)`, which now returns cached data as `Success` when offline (Task 7) — no change needed to the matching logic itself. This task adds the `cachedAt` surfacing and screen-level `NetworkStateView`/`CachedDataBanner` wiring.

**Files:**
- Modify: `lib/features/customer_order_details/presentation/cubit/order_details_state.dart:1-31`
- Modify: `lib/features/customer_order_details/presentation/cubit/order_details_cubit.dart:1-55`
- Modify: `lib/features/customer_order_details/presentation/views/order_details_screen.dart`
- Test: `test/features/customer_order_details/presentation/cubit/order_details_cubit_test.dart`

**Interfaces:**
- Consumes: same as Task 8 — `ConnectivityCubit.isOffline`, `CacheStore.cachedAt`, `OrderRepositoryImpl.historyCacheKey`, `NetworkStateView`/`CachedDataBanner`.
- Produces: `OrderDetailsSuccess.cachedAt` (new nullable `DateTime?` field).

- [ ] **Step 1: Add `cachedAt` to `OrderDetailsSuccess`**

```dart
// lib/features/customer_order_details/presentation/cubit/order_details_state.dart
import 'package:equatable/equatable.dart';
import '../../../customer_history/domain/entities/history_order.dart';

abstract class OrderDetailsState extends Equatable {
  const OrderDetailsState();

  @override
  List<Object?> get props => [];
}

class OrderDetailsInitial extends OrderDetailsState {}

class OrderDetailsLoading extends OrderDetailsState {}

class OrderDetailsSuccess extends OrderDetailsState {
  final HistoryOrder order;
  final DateTime? cachedAt;

  const OrderDetailsSuccess(this.order, {this.cachedAt});

  @override
  List<Object?> get props => [order, cachedAt];
}

class OrderDetailsError extends OrderDetailsState {
  final String message;

  const OrderDetailsError(this.message);

  @override
  List<Object?> get props => [message];
}
```

- [ ] **Step 2: Write the failing cubit test**

```dart
// test/features/customer_order_details/presentation/cubit/order_details_cubit_test.dart
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/cache_store.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/data/repositories/order_repository_impl.dart';
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';
import 'package:tawseel/features/customer_history/domain/usecases/list_orders_usecase.dart';
import 'package:tawseel/features/customer_order_details/presentation/cubit/order_details_cubit.dart';
import 'package:tawseel/features/customer_order_details/presentation/cubit/order_details_state.dart';

class MockListOrdersUseCase extends Mock implements ListOrdersUseCase {}

RemoteOrderSummary _summary(int id) => RemoteOrderSummary(
      id: id,
      formattedOrderId: '#SHP-$id',
      type: 'SHIPPING',
      status: 'PENDING',
      deliveryCost: 10,
      address: null,
      from: 'a',
      to: 'b',
      receiverPhone: '01000000000',
      receiverName: 'م',
      notes: null,
      createdAt: DateTime.utc(2026, 8, 11),
    );

void main() {
  late MockListOrdersUseCase listOrders;
  late OrdersHistoryStore store;
  late CacheStore cache;
  late ConnectivityCubit connectivity;

  setUp(() async {
    listOrders = MockListOrdersUseCase();
    store = OrdersHistoryStore();
    SharedPreferences.setMockInitialValues({});
    cache = CacheStore(await SharedPreferences.getInstance());
  });

  blocTest<OrderDetailsCubit, OrderDetailsState>(
    'match found while offline with a warm cache sets cachedAt',
    setUp: () async {
      connectivity = ConnectivityCubit(initial: ConnectivityResult.none, stream: const Stream.empty());
      await cache.save(OrderRepositoryImpl.historyCacheKey, {});
      when(() => listOrders.call(page: 1, limit: 20)).thenAnswer((_) async => Success([_summary(5)]));
    },
    build: () => OrderDetailsCubit(store, listOrders, cache, connectivity),
    act: (cubit) => cubit.loadOrderDetails('5'),
    expect: () => [
      isA<OrderDetailsLoading>(),
      isA<OrderDetailsSuccess>().having((s) => s.cachedAt, 'cachedAt', isNotNull),
    ],
    tearDown: () => connectivity.close(),
  );

  blocTest<OrderDetailsCubit, OrderDetailsState>(
    'match found while online sets cachedAt to null',
    setUp: () {
      connectivity = ConnectivityCubit(initial: ConnectivityResult.wifi, stream: const Stream.empty());
      when(() => listOrders.call(page: 1, limit: 20)).thenAnswer((_) async => Success([_summary(5)]));
    },
    build: () => OrderDetailsCubit(store, listOrders, cache, connectivity),
    act: (cubit) => cubit.loadOrderDetails('5'),
    expect: () => [
      isA<OrderDetailsLoading>(),
      isA<OrderDetailsSuccess>().having((s) => s.cachedAt, 'cachedAt', isNull),
    ],
    tearDown: () => connectivity.close(),
  );
}
```

- [ ] **Step 3: Run test to verify it fails**

Run: `flutter test test/features/customer_order_details/presentation/cubit/order_details_cubit_test.dart`
Expected: FAIL — constructor signature mismatch.

- [ ] **Step 4: Update `OrderDetailsCubit`**

```dart
// lib/features/customer_order_details/presentation/cubit/order_details_cubit.dart
import 'package:collection/collection.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/cache/cache_store.dart';
import '../../../../core/network/connectivity_cubit.dart';
import '../../../../core/network/result.dart';
import '../../../customer_history/data/orders_history_store.dart';
import '../../../customer_history/data/repositories/order_repository_impl.dart';
import '../../../customer_history/domain/usecases/list_orders_usecase.dart';
import 'order_details_state.dart';

@injectable
class OrderDetailsCubit extends Cubit<OrderDetailsState> {
  final OrdersHistoryStore _store;
  final ListOrdersUseCase _listOrdersUseCase;
  final CacheStore _cache;
  final ConnectivityCubit _connectivity;

  OrderDetailsCubit(this._store, this._listOrdersUseCase, this._cache, this._connectivity)
      : super(OrderDetailsInitial());

  Future<void> loadOrderDetails(String id) async {
    emit(OrderDetailsLoading());

    final orderId = int.tryParse(id);
    final cached = orderId != null ? _store.detailFor(orderId) : null;

    // Status/isActive must always come from the backend — the local session
    // cache is only a placeholder written at creation time (status hardcoded
    // to "pending") and never updated afterwards, so trusting it here shows
    // a stale status that drifts from what history/home display.
    // No single-order backend endpoint exists, so fall back to the first
    // history page only — matches the history screen's own page size instead
    // of over-fetching. That same call transparently returns offline-cached
    // data when offline (see OrderRepositoryImpl.listOrders).
    // ponytail: only finds orders within the most recent page; add a
    // GET /order/client/:id endpoint if deep links to older orders matter.
    final result = await _listOrdersUseCase.call(page: 1, limit: 20);
    switch (result) {
      case Success(data: final summaries):
        final match = summaries.where((s) => s.id.toString() == id).firstOrNull;
        final cachedAt = _connectivity.isOffline
            ? await _cache.cachedAt(OrderRepositoryImpl.historyCacheKey)
            : null;
        if (match != null) {
          // Cached `details` (e.g. full shopping cart items) isn't returned
          // by the list endpoint — keep it if present, but everything else
          // (status, isActive, canCancel, price) comes fresh from the backend.
          emit(OrderDetailsSuccess(
            match.toHistoryOrder().copyWith(details: cached?.details),
            cachedAt: cachedAt,
          ));
        } else if (cached != null) {
          // Older order outside the fetched page — better to show the stale
          // cached snapshot than nothing.
          emit(OrderDetailsSuccess(cached, cachedAt: cachedAt));
        } else {
          emit(const OrderDetailsError('لم يتم العثور على الطلب'));
        }
      case Failure(message: final message):
        if (cached != null) {
          emit(OrderDetailsSuccess(cached));
        } else {
          emit(OrderDetailsError(message));
        }
    }
  }
}
```

- [ ] **Step 5: Run test to verify it passes**

Run: `flutter test test/features/customer_order_details/presentation/cubit/order_details_cubit_test.dart`
Expected: PASS (2 tests)

- [ ] **Step 6: Update `order_details_screen.dart`**

Add imports:

```dart
import '../../../../core/widgets/cached_data_banner.dart';
import '../../../../core/widgets/network_state_view.dart';
```

Replace the `if (state is OrderDetailsLoading) { ... }` block with:

```dart
            if (state is OrderDetailsLoading) {
              return const NetworkStateView(kind: NetworkViewKind.loading);
```

Replace the `else if (state is OrderDetailsError) { ... }` block (lines 120-126) with:

```dart
            } else if (state is OrderDetailsError) {
              return NetworkStateView(
                kind: NetworkViewKind.error,
                message: state.message,
                onRetry: () => context.read<OrderDetailsCubit>().loadOrderDetails(orderId),
              );
```

In the `OrderDetailsSuccess` branch, right after `final order = state.order;` add the cached banner as the first child of the existing `Column` inside the `SingleChildScrollView` (the `Column` that currently starts with the "Status Bento Box" `Container`):

```dart
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (state.cachedAt != null)
                            CachedDataBanner(
                              cachedAt: state.cachedAt!,
                              onRetry: () => context.read<OrderDetailsCubit>().loadOrderDetails(orderId),
                            ),
                          if (state.cachedAt != null) const SizedBox(height: 14),
                          // Status Bento Box
                          Container(
```

- [ ] **Step 7: Analyze**

Run: `flutter analyze lib/features/customer_order_details`
Expected: no issues.

- [ ] **Step 8: Regenerate DI**

Run: `dart run build_runner build --delete-conflicting-outputs`

- [ ] **Step 9: Commit**

```bash
git add lib/features/customer_order_details test/features/customer_order_details/presentation/cubit/order_details_cubit_test.dart lib/core/di/injection.config.dart
git commit -m "feat(offline): show cached order details with a stale-data banner"
```

---

### Task 10: Captain earnings offline cache

**Files:**
- Modify: `lib/features/driver_earnings/domain/entities/captain_stats_entity.dart`
- Modify: `lib/features/driver_earnings/data/repositories/captain_stats_repository_impl.dart` (from Task 4's state)
- Test: `test/features/driver_earnings/data/repositories/captain_stats_repository_impl_test.dart`

**Interfaces:**
- Consumes: `CacheStore` (Task 3), `ConnectivityCubit` (Task 1).
- Produces: `CaptainStatsPeriod.toJson()`/`.fromJson()`; `CaptainStatsRepositoryImpl(CaptainStatsRemoteDataSource, CacheStore, ConnectivityCubit)`; cache key `CaptainStatsRepositoryImpl.statsCacheKey = 'captain_stats'`.

- [ ] **Step 1: Add JSON round-trip to `CaptainStatsPeriod`**

In `lib/features/driver_earnings/domain/entities/captain_stats_entity.dart`, add inside the class:

```dart
  Map<String, dynamic> toJson() => {
        'period': period,
        'totalOrders': totalOrders,
        'totalDeliveryCost': totalDeliveryCost,
      };

  factory CaptainStatsPeriod.fromJson(Map<String, dynamic> json) => CaptainStatsPeriod(
        period: json['period'] as String,
        totalOrders: json['totalOrders'] as int,
        totalDeliveryCost: (json['totalDeliveryCost'] as num).toDouble(),
      );
```

- [ ] **Step 2: Write the failing repository tests**

```dart
// test/features/driver_earnings/data/repositories/captain_stats_repository_impl_test.dart
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/cache_store.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/features/driver_earnings/data/datasources/captain_stats_remote_datasource.dart';
import 'package:tawseel/features/driver_earnings/data/repositories/captain_stats_repository_impl.dart';
import 'package:tawseel/features/driver_earnings/domain/entities/captain_stats_entity.dart';

class MockCaptainStatsRemoteDataSource extends Mock implements CaptainStatsRemoteDataSource {}

const _period = CaptainStatsPeriod(period: 'today', totalOrders: 3, totalDeliveryCost: 45);

void main() {
  late MockCaptainStatsRemoteDataSource remote;
  late CacheStore cache;
  late CaptainStatsRepositoryImpl repository;

  setUp(() async {
    remote = MockCaptainStatsRemoteDataSource();
    SharedPreferences.setMockInitialValues({});
    cache = CacheStore(await SharedPreferences.getInstance());
  });

  test('success writes to cache and returns fresh data', () async {
    when(() => remote.getStats()).thenAnswer((_) async => [_period]);
    final connectivity = ConnectivityCubit(initial: ConnectivityResult.wifi, stream: const Stream.empty());
    repository = CaptainStatsRepositoryImpl(remote, cache, connectivity);

    final result = await repository.getStats();

    expect(result, isA<Success<List<CaptainStatsPeriod>>>());
    expect(await cache.cachedAt(CaptainStatsRepositoryImpl.statsCacheKey), isNotNull);
    connectivity.close();
  });

  test('failure while offline with a warm cache returns the cached Success', () async {
    await cache.save(CaptainStatsRepositoryImpl.statsCacheKey, {
      'stats': [_period.toJson()],
    });
    when(() => remote.getStats()).thenThrow(
      DioException(requestOptions: RequestOptions(path: '/x'), type: DioExceptionType.connectionError),
    );
    final connectivity = ConnectivityCubit(initial: ConnectivityResult.none, stream: const Stream.empty());
    repository = CaptainStatsRepositoryImpl(remote, cache, connectivity);

    final result = await repository.getStats();

    expect(result, isA<Success<List<CaptainStatsPeriod>>>());
    expect((result as Success).data.single.totalOrders, 3);
    connectivity.close();
  });

  test('failure while online returns Failure, does not read cache', () async {
    when(() => remote.getStats()).thenThrow(
      DioException(requestOptions: RequestOptions(path: '/x'), type: DioExceptionType.badResponse),
    );
    final connectivity = ConnectivityCubit(initial: ConnectivityResult.wifi, stream: const Stream.empty());
    repository = CaptainStatsRepositoryImpl(remote, cache, connectivity);

    final result = await repository.getStats();

    expect(result, isA<Failure<List<CaptainStatsPeriod>>>());
    connectivity.close();
  });
}
```

- [ ] **Step 3: Run tests to verify they fail**

Run: `flutter test test/features/driver_earnings/data/repositories/captain_stats_repository_impl_test.dart`
Expected: FAIL — constructor signature mismatch.

- [ ] **Step 4: Update `CaptainStatsRepositoryImpl`**

```dart
// lib/features/driver_earnings/data/repositories/captain_stats_repository_impl.dart
import 'package:injectable/injectable.dart';
import '../../../../core/cache/cache_store.dart';
import '../../../../core/network/connectivity_cubit.dart';
import '../../../../core/network/map_dio_error.dart';
import '../../../../core/network/result.dart';
import '../../domain/entities/captain_stats_entity.dart';
import '../../domain/repositories/captain_stats_repository.dart';
import '../datasources/captain_stats_remote_datasource.dart';

@LazySingleton(as: CaptainStatsRepository)
class CaptainStatsRepositoryImpl implements CaptainStatsRepository {
  final CaptainStatsRemoteDataSource _remote;
  final CacheStore _cache;
  final ConnectivityCubit _connectivity;
  CaptainStatsRepositoryImpl(this._remote, this._cache, this._connectivity);

  static const statsCacheKey = 'captain_stats';

  @override
  Future<Result<List<CaptainStatsPeriod>>> getStats() async {
    try {
      final stats = await _remote.getStats();
      await _cache.save(statsCacheKey, {'stats': stats.map((s) => s.toJson()).toList()});
      return Success(stats);
    } catch (e) {
      if (_connectivity.isOffline) {
        final cached = await _cache.read(statsCacheKey, (json) => json);
        if (cached != null) {
          final stats = (cached.value['stats'] as List)
              .cast<Map<String, dynamic>>()
              .map(CaptainStatsPeriod.fromJson)
              .toList();
          return Success(stats);
        }
      }
      return Failure(mapDioError(e));
    }
  }
}
```

- [ ] **Step 5: Run tests to verify they pass**

Run: `flutter test test/features/driver_earnings/data/repositories/captain_stats_repository_impl_test.dart`
Expected: PASS (3 tests)

- [ ] **Step 6: Regenerate DI and analyze**

Run: `dart run build_runner build --delete-conflicting-outputs`
Run: `flutter analyze lib/features/driver_earnings/data lib/features/driver_earnings/domain`
Expected: no issues.

- [ ] **Step 7: Commit**

```bash
git add lib/features/driver_earnings/domain/entities/captain_stats_entity.dart lib/features/driver_earnings/data/repositories/captain_stats_repository_impl.dart test/features/driver_earnings/data/repositories/captain_stats_repository_impl_test.dart lib/core/di/injection.config.dart
git commit -m "feat(offline): cache captain stats, serve them when offline"
```

---

### Task 11: `DriverStatsCubit`/`DriverEarningsScreen` — offline UI

**Files:**
- Modify: `lib/features/driver_earnings/presentation/cubit/driver_stats_state.dart:1-29`
- Modify: `lib/features/driver_earnings/presentation/cubit/driver_stats_cubit.dart:1-25`
- Modify: `lib/features/driver_earnings/presentation/views/driver_earnings_screen.dart`
- Test: `test/features/driver_earnings/presentation/cubit/driver_stats_cubit_test.dart`

**Interfaces:**
- Consumes: `ConnectivityCubit.isOffline` (Task 1), `CacheStore.cachedAt` (Task 3), `CaptainStatsRepositoryImpl.statsCacheKey` (Task 10), `NetworkStateView`/`CachedDataBanner` (Task 5).
- Produces: `DriverStatsLoaded.cachedAt` (new nullable `DateTime?` field).

- [ ] **Step 1: Add `cachedAt` to `DriverStatsLoaded`**

```dart
// lib/features/driver_earnings/presentation/cubit/driver_stats_state.dart
import 'package:equatable/equatable.dart';
import '../../domain/entities/captain_stats_entity.dart';

sealed class DriverStatsState extends Equatable {
  const DriverStatsState();

  @override
  List<Object?> get props => [];
}

class DriverStatsLoading extends DriverStatsState {
  const DriverStatsLoading();
}

class DriverStatsLoaded extends DriverStatsState {
  final List<CaptainStatsPeriod> stats;
  final DateTime? cachedAt;
  const DriverStatsLoaded(this.stats, {this.cachedAt});

  @override
  List<Object?> get props => [stats, cachedAt];
}

class DriverStatsError extends DriverStatsState {
  final String message;
  const DriverStatsError(this.message);

  @override
  List<Object?> get props => [message];
}
```

- [ ] **Step 2: Write the failing cubit test**

```dart
// test/features/driver_earnings/presentation/cubit/driver_stats_cubit_test.dart
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/cache_store.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/features/driver_earnings/data/repositories/captain_stats_repository_impl.dart';
import 'package:tawseel/features/driver_earnings/domain/entities/captain_stats_entity.dart';
import 'package:tawseel/features/driver_earnings/domain/usecases/get_captain_stats_usecase.dart';
import 'package:tawseel/features/driver_earnings/presentation/cubit/driver_stats_cubit.dart';
import 'package:tawseel/features/driver_earnings/presentation/cubit/driver_stats_state.dart';

class MockGetCaptainStatsUseCase extends Mock implements GetCaptainStatsUseCase {}

const _period = CaptainStatsPeriod(period: 'today', totalOrders: 1, totalDeliveryCost: 10);

void main() {
  late MockGetCaptainStatsUseCase useCase;
  late CacheStore cache;
  late ConnectivityCubit connectivity;

  setUp(() async {
    useCase = MockGetCaptainStatsUseCase();
    SharedPreferences.setMockInitialValues({});
    cache = CacheStore(await SharedPreferences.getInstance());
  });

  blocTest<DriverStatsCubit, DriverStatsState>(
    'loadStats while offline with a warm cache sets cachedAt',
    setUp: () async {
      connectivity = ConnectivityCubit(initial: ConnectivityResult.none, stream: const Stream.empty());
      await cache.save(CaptainStatsRepositoryImpl.statsCacheKey, {});
      when(() => useCase.call()).thenAnswer((_) async => const Success([_period]));
    },
    build: () => DriverStatsCubit(useCase, cache, connectivity),
    act: (cubit) => cubit.loadStats(),
    expect: () => [
      isA<DriverStatsLoading>(),
      isA<DriverStatsLoaded>().having((s) => s.cachedAt, 'cachedAt', isNotNull),
    ],
    tearDown: () => connectivity.close(),
  );

  blocTest<DriverStatsCubit, DriverStatsState>(
    'loadStats while online sets cachedAt to null',
    setUp: () {
      connectivity = ConnectivityCubit(initial: ConnectivityResult.wifi, stream: const Stream.empty());
      when(() => useCase.call()).thenAnswer((_) async => const Success([_period]));
    },
    build: () => DriverStatsCubit(useCase, cache, connectivity),
    act: (cubit) => cubit.loadStats(),
    expect: () => [
      isA<DriverStatsLoading>(),
      isA<DriverStatsLoaded>().having((s) => s.cachedAt, 'cachedAt', isNull),
    ],
    tearDown: () => connectivity.close(),
  );
}
```

- [ ] **Step 3: Run test to verify it fails**

Run: `flutter test test/features/driver_earnings/presentation/cubit/driver_stats_cubit_test.dart`
Expected: FAIL — constructor signature mismatch.

- [ ] **Step 4: Update `DriverStatsCubit`**

```dart
// lib/features/driver_earnings/presentation/cubit/driver_stats_cubit.dart
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/cache/cache_store.dart';
import '../../../../core/network/connectivity_cubit.dart';
import '../../../../core/network/result.dart';
import '../../data/repositories/captain_stats_repository_impl.dart';
import '../../domain/usecases/get_captain_stats_usecase.dart';
import 'driver_stats_state.dart';

@injectable
class DriverStatsCubit extends Cubit<DriverStatsState> {
  final GetCaptainStatsUseCase _getStats;
  final CacheStore _cache;
  final ConnectivityCubit _connectivity;
  DriverStatsCubit(this._getStats, this._cache, this._connectivity) : super(const DriverStatsLoading());

  Future<void> loadStats() async {
    emit(const DriverStatsLoading());
    final result = await _getStats();
    if (isClosed) return;

    switch (result) {
      case Success(data: final stats):
        // A Success while offline came from the repository's cache fallback
        // (Task 10) — surface when it was cached so the UI can flag it.
        final cachedAt =
            _connectivity.isOffline ? await _cache.cachedAt(CaptainStatsRepositoryImpl.statsCacheKey) : null;
        emit(DriverStatsLoaded(stats, cachedAt: cachedAt));
      case Failure(message: final message):
        emit(DriverStatsError(message));
    }
  }
}
```

- [ ] **Step 5: Run test to verify it passes**

Run: `flutter test test/features/driver_earnings/presentation/cubit/driver_stats_cubit_test.dart`
Expected: PASS (2 tests)

- [ ] **Step 6: Update `DriverEarningsScreen`**

In `lib/features/driver_earnings/presentation/views/driver_earnings_screen.dart`, add imports:

```dart
import '../../../../core/widgets/cached_data_banner.dart';
import '../../../../core/widgets/network_state_view.dart';
```

Replace the `switch (statsState)` expression's `DriverStatsLoading()` and `DriverStatsError` arms:

```dart
                DriverStatsLoading() => const NetworkStateView(kind: NetworkViewKind.loading),
                DriverStatsError(:final message) => NetworkStateView(
                  kind: NetworkViewKind.error,
                  message: message,
                  onRetry: () => context.read<DriverStatsCubit>().loadStats(),
                ),
```

Change the `DriverStatsLoaded` arm to wrap the existing cards with a cached banner:

```dart
                DriverStatsLoaded(:final stats, :final cachedAt) => Column(
                  children: [
                    if (cachedAt != null)
                      CachedDataBanner(
                        cachedAt: cachedAt,
                        onRetry: () => context.read<DriverStatsCubit>().loadStats(),
                      ),
                    _buildStatsCards(stats),
                  ],
                ),
```

- [ ] **Step 7: Analyze**

Run: `flutter analyze lib/features/driver_earnings`
Expected: no issues.

- [ ] **Step 8: Regenerate DI**

Run: `dart run build_runner build --delete-conflicting-outputs`

- [ ] **Step 9: Commit**

```bash
git add lib/features/driver_earnings test/features/driver_earnings/presentation/cubit/driver_stats_cubit_test.dart lib/core/di/injection.config.dart
git commit -m "feat(offline): show cached captain stats with a stale-data banner"
```

---

### Task 12: Captain forced-unavailable on disconnect

**Files:**
- Modify: `lib/features/driver_home/presentation/cubit/driver_session_cubit.dart:1-61`
- Test: `test/features/driver_home/presentation/cubit/driver_session_cubit_test.dart`

**Interfaces:**
- Consumes: `ConnectivityCubit` (Task 1) — full `Stream<ConnectivityState>` via `.stream`, plus `.state`/`.isOffline`.

- [ ] **Step 1: Write the failing test**

Only the new behavior is tested here — this cubit has no existing test file to extend.

```dart
// test/features/driver_home/presentation/cubit/driver_session_cubit_test.dart
import 'dart:async';
import 'package:bloc_test/bloc_test.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/features/driver_home/data/active_order_store.dart';
import 'package:tawseel/features/driver_home/domain/usecases/accept_order_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/deliver_order_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/get_available_order_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/reject_order_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/update_status_usecase.dart';
import 'package:tawseel/features/driver_home/presentation/cubit/driver_session_cubit.dart';
import 'package:tawseel/features/driver_home/presentation/cubit/driver_session_state.dart';

class MockGetAvailableOrderUseCase extends Mock implements GetAvailableOrderUseCase {}

class MockAcceptOrderUseCase extends Mock implements AcceptOrderUseCase {}

class MockRejectOrderUseCase extends Mock implements RejectOrderUseCase {}

class MockDeliverOrderUseCase extends Mock implements DeliverOrderUseCase {}

class MockUpdateStatusUseCase extends Mock implements UpdateStatusUseCase {}

void main() {
  late MockGetAvailableOrderUseCase getAvailableOrder;
  late MockAcceptOrderUseCase acceptOrder;
  late MockRejectOrderUseCase rejectOrder;
  late MockDeliverOrderUseCase deliverOrder;
  late MockUpdateStatusUseCase updateStatus;
  late ActiveOrderStore activeOrderStore;
  late StreamController<List<ConnectivityResult>> connectivityStream;
  late ConnectivityCubit connectivity;

  setUp(() async {
    getAvailableOrder = MockGetAvailableOrderUseCase();
    acceptOrder = MockAcceptOrderUseCase();
    rejectOrder = MockRejectOrderUseCase();
    deliverOrder = MockDeliverOrderUseCase();
    updateStatus = MockUpdateStatusUseCase();
    SharedPreferences.setMockInitialValues({});
    activeOrderStore = ActiveOrderStore(await SharedPreferences.getInstance());
    when(() => getAvailableOrder.call()).thenAnswer((_) async => const Success(null));
    connectivityStream = StreamController<List<ConnectivityResult>>();
    connectivity = ConnectivityCubit(initial: ConnectivityResult.wifi, stream: connectivityStream.stream);
  });

  tearDown(() {
    connectivityStream.close();
    connectivity.close();
  });

  blocTest<DriverSessionCubit, DriverSessionState>(
    'going offline while available forces isAvailable to false with a hint message, no backend call',
    build: () => DriverSessionCubit(
      getAvailableOrder,
      acceptOrder,
      rejectOrder,
      deliverOrder,
      updateStatus,
      activeOrderStore,
      connectivity,
    ),
    seed: () => const DriverSessionReady(completedOrders: [], isAvailable: true),
    act: (cubit) => connectivityStream.add([ConnectivityResult.none]),
    wait: const Duration(milliseconds: 10),
    expect: () => [
      isA<DriverSessionReady>()
          .having((s) => s.isAvailable, 'isAvailable', isFalse)
          .having((s) => s.snackbarMessage, 'snackbarMessage', isNotNull),
    ],
    verify: (_) => verifyNever(() => updateStatus.call(any())),
  );

  blocTest<DriverSessionCubit, DriverSessionState>(
    'going offline while already unavailable does nothing',
    build: () => DriverSessionCubit(
      getAvailableOrder,
      acceptOrder,
      rejectOrder,
      deliverOrder,
      updateStatus,
      activeOrderStore,
      connectivity,
    ),
    seed: () => const DriverSessionReady(completedOrders: [], isAvailable: false),
    act: (cubit) => connectivityStream.add([ConnectivityResult.none]),
    wait: const Duration(milliseconds: 10),
    expect: () => [],
  );
}
```

- [ ] **Step 2: Run test to verify it fails**

Run: `flutter test test/features/driver_home/presentation/cubit/driver_session_cubit_test.dart`
Expected: FAIL — constructor signature mismatch (no `ConnectivityCubit` param yet).

- [ ] **Step 3: Update `DriverSessionCubit`**

In `lib/features/driver_home/presentation/cubit/driver_session_cubit.dart`, add imports:

```dart
import '../../../../core/network/connectivity_cubit.dart';
```

Add the field, constructor param, subscription, and offline handler. Change:

```dart
@lazySingleton
class DriverSessionCubit extends Cubit<DriverSessionState> {
  final GetAvailableOrderUseCase _getAvailableOrder;
  final AcceptOrderUseCase _acceptOrder;
  final RejectOrderUseCase _rejectOrder;
  final DeliverOrderUseCase _deliverOrder;
  final UpdateStatusUseCase _updateStatus;
  final ActiveOrderStore _activeOrderStore;
```

to:

```dart
@lazySingleton
class DriverSessionCubit extends Cubit<DriverSessionState> {
  final GetAvailableOrderUseCase _getAvailableOrder;
  final AcceptOrderUseCase _acceptOrder;
  final RejectOrderUseCase _rejectOrder;
  final DeliverOrderUseCase _deliverOrder;
  final UpdateStatusUseCase _updateStatus;
  final ActiveOrderStore _activeOrderStore;
  final ConnectivityCubit _connectivity;
  StreamSubscription<ConnectivityState>? _connectivitySub;
```

Change the constructor:

```dart
  DriverSessionCubit(
    this._getAvailableOrder,
    this._acceptOrder,
    this._rejectOrder,
    this._deliverOrder,
    this._updateStatus,
    this._activeOrderStore,
  ) : super(const DriverSessionInitial()) {
    init();
  }
```

to:

```dart
  DriverSessionCubit(
    this._getAvailableOrder,
    this._acceptOrder,
    this._rejectOrder,
    this._deliverOrder,
    this._updateStatus,
    this._activeOrderStore,
    this._connectivity,
  ) : super(const DriverSessionInitial()) {
    _connectivitySub = _connectivity.stream.listen(_onConnectivityChanged);
    init();
  }

  /// Going offline while available: there's no connection to poll or accept
  /// offers with, so pause the poll and force the toggle off locally — no
  /// backend call (there's nothing to make it with). Deliberately does NOT
  /// auto-resume availability on reconnect; the captain must manually
  /// re-toggle, same as after any other reason they went unavailable.
  void _onConnectivityChanged(ConnectivityState connectivityState) {
    if (connectivityState is! ConnectivityOffline) return;
    if (!state.isAvailable) return;
    _pollTimer?.cancel();
    emit(
      _ready().copyWith(
        isAvailable: false,
        clearAvailableOffer: true,
        snackbarMessage: 'تم إيقاف التوفر تلقائيًا لفقدان الاتصال',
      ),
    );
  }
```

Update `close()`:

```dart
  @override
  Future<void> close() {
    _pollTimer?.cancel();
    return super.close();
  }
```

to:

```dart
  @override
  Future<void> close() {
    _pollTimer?.cancel();
    _connectivitySub?.cancel();
    return super.close();
  }
```

- [ ] **Step 4: Run test to verify it passes**

Run: `flutter test test/features/driver_home/presentation/cubit/driver_session_cubit_test.dart`
Expected: PASS (2 tests)

- [ ] **Step 5: Regenerate DI and analyze**

Run: `dart run build_runner build --delete-conflicting-outputs`
Run: `flutter analyze lib/features/driver_home/presentation/cubit/driver_session_cubit.dart`
Expected: no issues.

- [ ] **Step 6: Full test suite + manual smoke check**

Run: `flutter test`
Expected: all tests pass (including the pre-existing suite, unaffected by this plan).

Run: `flutter analyze`
Expected: no issues anywhere in the project.

- [ ] **Step 7: Commit**

```bash
git add lib/features/driver_home/presentation/cubit/driver_session_cubit.dart test/features/driver_home/presentation/cubit/driver_session_cubit_test.dart lib/core/di/injection.config.dart
git commit -m "feat(offline): force captain unavailable on disconnect, manual re-toggle required"
```

---

## Follow-up (not this plan)

- Retrofit every remaining data-fetching screen (home, shop, shipping, pricing, ads, profile, dashboard, notifications, driver order details) to the same cache + `NetworkStateView`/`CachedDataBanner` pattern established here.
- Rewire the other `_mapError` duplicates (`captain_order_repository_impl.dart`, `pricing_repository_impl.dart`, `ads_repository_impl.dart`, `password_reset_cubit.dart`, `auth_repository_impl.dart`) to `mapDioError`.
- Consider a real reachability check if the device-connected-but-no-internet gap proves to matter in practice.
