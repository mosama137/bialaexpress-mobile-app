import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:package_info_plus_platform_interface/package_info_data.dart';
import 'package:package_info_plus_platform_interface/package_info_platform_interface.dart';
import 'package:tawseel/app.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/api_client.dart';
import 'package:tawseel/core/network/maintenance_notifier.dart';
import 'package:tawseel/core/network/update_required_notifier.dart';
import 'package:tawseel/core/router/app_router.dart';
import 'package:tawseel/core/services/coverage_controller.dart';
import 'package:tawseel/core/services/app_rating_service.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/storage/token_storage.dart';
import 'package:tawseel/core/widgets/update_required_screen.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/driver_home/presentation/cubit/driver_session_cubit.dart';

class _TokenStorage extends Mock implements TokenStorage {}

class _StorageService extends Mock implements StorageService {}

class _DriverSession extends Mock implements DriverSessionCubit {}

class _Coverage extends Mock implements CoverageController {}

class _PackageReader extends PackageInfoPlatform {
  @override
  Future<PackageInfoData> getAll({String? baseUrl}) async => PackageInfoData(
    appName: 'Test',
    packageName: 'test.mobile',
    version: '2.3.4',
    buildNumber: '87',
    buildSignature: '',
  );
}

class _NoNetwork extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      throw StateError('Force-update tests must not open network connections');
}

class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final called = Completer<void>();
  int status = 200;
  Object? body = {'success': true};
  bool offline = false;
  Completer<void>? pending;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    if (!called.isCompleted) called.complete();
    await pending?.future;
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
        error: const SocketException('Offline test fixture'),
      );
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const rejected = {'error': 'FORBIDDEN', 'message': 'Invalid Token'};
  late _TokenStorage tokens;
  late _StorageService storage;
  late _DriverSession driver;
  late _Adapter adapter;
  late ApiClient client;
  HttpOverrides? previousHttpOverrides;
  late PackageInfoPlatform previousPackageReader;

  setUp(() async {
    previousPackageReader = PackageInfoPlatform.instance;
    PackageInfoPlatform.instance = _PackageReader();
    previousHttpOverrides = HttpOverrides.current;
    HttpOverrides.global = _NoNetwork();
    // In-memory configuration only; never load the application's .env asset.
    dotenv.testLoad(
      fileInput: 'API_BASE_URL=https://example.invalid\nAPP_TOKEN=test-build',
    );
    updateRequiredNotifier.value = false;
    maintenanceNotifier.markUp();
    maintenanceNotifier.returnLocation = null;
    tokens = _TokenStorage();
    storage = _StorageService();
    driver = _DriverSession();
    when(() => tokens.getToken()).thenAnswer((_) async => null);
    when(() => tokens.getRefreshToken()).thenAnswer((_) async => null);
    when(() => storage.getUserRole()).thenReturn(null);
    when(() => storage.sessionGeneration).thenReturn(0);
    when(() => storage.isLoggingOut).thenReturn(false);
    when(() => storage.isCurrentSession(any())).thenReturn(true);
    when(() => storage.isOnboardingCompleted()).thenReturn(true);
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    getIt.registerSingleton<StorageService>(storage);
    getIt.registerSingleton<AppRatingService>(AppRatingService(prefs));
    getIt.registerSingleton<OrdersHistoryStore>(OrdersHistoryStore(prefs));
    getIt.registerSingleton<DriverSessionCubit>(driver);
    final coverage = _Coverage();
    when(() => coverage.isCustomer).thenReturn(false);
    when(() => coverage.status).thenReturn(CoverageStatus.idle);
    getIt.registerSingleton<CoverageController>(coverage);
    adapter = _Adapter();
    client = ApiClient(tokens, storage);
    client.dio.httpClientAdapter = adapter;
    client.sessionDio.httpClientAdapter = adapter;
    getIt.registerSingleton<ApiClient>(client);
  });

  tearDown(() async {
    PackageInfoPlatform.instance = previousPackageReader;
    client.dispose();
    client.dio.close(force: true);
    await getIt.reset();
    updateRequiredNotifier.value = false;
    maintenanceNotifier.markUp();
    maintenanceNotifier.returnLocation = null;
    dotenv.clean();
    HttpOverrides.global = previousHttpOverrides;
  });

  void expectNoSessionSideEffects() {
    verifyNever(() => tokens.getRefreshToken());
    verifyNever(() => tokens.clearToken());
    verifyNever(() => storage.clearSession());
    // Logout starts here, before storage cleanup, so detect even partial attempts.
    verifyNever(() => driver.reset());
  }

  test(
    'exact app-token rejection sets a sticky gate and propagates the error',
    () async {
      adapter
        ..status = 403
        ..body = rejected;
      await expectLater(
        client.dio.get<dynamic>('/client/pricing'),
        throwsA(
          isA<DioException>().having(
            (e) => e.response?.statusCode,
            'status',
            403,
          ),
        ),
      );
      expect(updateRequiredNotifier.value, isTrue);
      expect(maintenanceNotifier.isDown, isFalse);

      adapter
        ..status = 200
        ..body = {'success': true};
      await client.dio.get<dynamic>('/client/pricing');
      expect(updateRequiredNotifier.value, isTrue);
      adapter
        ..status = 403
        ..body = {'error': 'FORBIDDEN', 'message': 'Permission denied'};
      await expectLater(
        client.dio.get<dynamic>('/client/pricing'),
        throwsA(isA<DioException>()),
      );
      await client.checkAppCompatibility();
      expect(
        adapter.requests,
        hasLength(3),
        reason: 'A rejected build must not retry compatibility',
      );
      expect(updateRequiredNotifier.value, isTrue);
      expectNoSessionSideEffects();
    },
  );

  for (final scenario in <({String name, int status, Object? body})>[
    (
      name: 'ordinary permission denial',
      status: 403,
      body: {'error': 'FORBIDDEN', 'message': 'Permission denied'},
    ),
    (
      name: 'disabled account',
      status: 403,
      body: {'error': 'ACCOUNT_DISABLED', 'message': 'Invalid Token'},
    ),
    (
      name: 'wrong message case',
      status: 403,
      body: {'error': 'FORBIDDEN', 'message': 'Invalid token'},
    ),
    (
      name: 'wrong error case',
      status: 403,
      body: {'error': 'forbidden', 'message': 'Invalid Token'},
    ),
    (name: 'missing message', status: 403, body: {'error': 'FORBIDDEN'}),
    (name: 'missing error', status: 403, body: {'message': 'Invalid Token'}),
    (name: 'null body', status: 403, body: null),
    (name: 'string body', status: 403, body: 'Invalid Token'),
    (name: 'list body', status: 403, body: [rejected]),
    (name: 'public unauthorized', status: 401, body: rejected),
    (name: 'server error', status: 500, body: rejected),
  ]) {
    test('${scenario.name} does not require an update', () async {
      expect(isAppTokenRejected(scenario.status, scenario.body), isFalse);
      adapter
        ..status = scenario.status
        ..body = scenario.body;
      await expectLater(
        client.dio.get<dynamic>('/auth/app-check'),
        throwsA(isA<DioException>()),
      );
      expect(updateRequiredNotifier.value, isFalse);
      expectNoSessionSideEffects();
    });
  }

  test(
    'classifier requires the exact status and tolerates extra response fields',
    () {
      expect(isAppTokenRejected(403, {...rejected, 'success': false}), isTrue);
      expect(isAppTokenRejected(null, rejected), isFalse);
      expect(isAppTokenRejected(200, rejected), isFalse);
    },
  );

  for (final path in [
    '/auth/otp/request',
    '/auth/otp/verify',
    '/auth/register/complete',
    '/auth/app-check',
    '/auth/refresh-token',
  ]) {
    test(
      'public 401 from $path never refreshes or logs out a stale session',
      () async {
        when(() => tokens.getToken()).thenAnswer((_) async => 'stale-access');
        when(() => storage.getUserRole()).thenReturn('customer');
        adapter
          ..status = 401
          ..body = {'error': 'UNAUTHORIZED', 'message': 'Invalid OTP'};
        await expectLater(
          client.dio.request<dynamic>(
            path,
            options: Options(
              method: path == '/auth/app-check' ? 'GET' : 'POST',
            ),
          ),
          throwsA(
            isA<DioException>().having(
              (e) => e.response?.statusCode,
              'status',
              401,
            ),
          ),
        );
        expect(adapter.requests, hasLength(1));
        expect(updateRequiredNotifier.value, isFalse);
        expectNoSessionSideEffects();
      },
    );
  }

  test(
    'logged-out compatibility uses only GET app-check without OTP payloads',
    () async {
      await client.checkAppCompatibility();
      final request = adapter.requests.single;
      expect(request.method, 'GET');
      expect(request.path, '/auth/app-check');
      expect(request.data, isNull);
      expect(request.queryParameters, isEmpty);
      expect(request.headers['Authorization'], isNull);
      expect(request.headers['x-app-token'], 'test-build');
      expect(request.headers['x-app-kind'], 'mobile');
      expect(request.headers['x-app-platform'], 'android');
      expect(request.headers['x-app-version'], '2.3.4');
      expect(request.headers['x-app-build'], '87');
      expect(updateRequiredNotifier.value, isFalse);
      expectNoSessionSideEffects();
    },
  );

  test('offline compatibility does not gate and can be retried', () async {
    adapter.offline = true;
    await client.checkAppCompatibility();
    expect(updateRequiredNotifier.value, isFalse);
    adapter
      ..offline = false
      ..status = 403
      ..body = rejected;
    await client.checkAppCompatibility();
    expect(adapter.requests, hasLength(2));
    expect(updateRequiredNotifier.value, isTrue);
    expectNoSessionSideEffects();
  });

  test('overlapping compatibility checks make one request', () async {
    adapter.pending = Completer<void>();
    final first = client.checkAppCompatibility();
    await adapter.called.future;
    await client.checkAppCompatibility();
    expect(adapter.requests, hasLength(1));
    adapter.pending!.complete();
    await first;
    await client.checkAppCompatibility();
    expect(adapter.requests, hasLength(2));
  });

  for (final outcome in ['accepted', 'rejected', 'offline']) {
    testWidgets('logged-out App startup checks compatibility: $outcome', (
      tester,
    ) async {
      adapter
        ..status = outcome == 'rejected' ? 403 : 200
        ..body = outcome == 'rejected' ? rejected : {'success': true}
        ..offline = outcome == 'offline';
      final handled = Completer<void>();
      client.dio.interceptors.add(
        InterceptorsWrapper(
          onResponse: (response, handler) {
            handled.complete();
            handler.next(response);
          },
          onError: (error, handler) {
            handled.complete();
            handler.next(error);
          },
        ),
      );
      appRouter.go('/splash');
      await tester.pumpWidget(const App());
      // Advance Dio's queued interceptor timers without waiting for the
      // splash screen's continuously repeating animation to settle.
      for (var frame = 0; frame < 100 && !handled.isCompleted; frame++) {
        await tester.pump(const Duration(milliseconds: 10));
      }
      expect(handled.isCompleted, isTrue);
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(adapter.requests, hasLength(1));
      expect(adapter.requests.single.path, '/auth/app-check');
      expect(adapter.requests.single.method, 'GET');
      expect(adapter.requests.single.data, isNull);
      expect(adapter.requests.single.headers['Authorization'], isNull);
      expect(updateRequiredNotifier.value, outcome == 'rejected');
      expect(
        find.byType(UpdateRequiredScreen),
        outcome == 'rejected' ? findsOneWidget : findsNothing,
      );
      expectNoSessionSideEffects();
      // Dispose splash before draining its delayed navigation callback.
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 3));
    });
  }

  testWidgets(
    'router reacts to rejection and keeps the gate across navigation',
    (tester) async {
      appRouter.go('/splash');
      await tester.pumpWidget(MaterialApp.router(routerConfig: appRouter));
      await tester.pump();
      expect(find.byType(UpdateRequiredScreen), findsNothing);
      updateRequiredNotifier.value = true;
      await tester.pumpAndSettle();
      expect(find.byType(UpdateRequiredScreen), findsOneWidget);

      for (final role in <String?>[null, 'customer', 'driver']) {
        when(() => storage.getUserRole()).thenReturn(role);
        when(() => storage.isOnboardingCompleted()).thenReturn(role != null);
        for (final path in [
          '/login',
          '/onboarding',
          '/customer/home',
          '/driver/home',
          '/update-required?bypass=1',
        ]) {
          appRouter.go(path);
          await tester.pumpAndSettle();
          expect(
            appRouter.routeInformationProvider.value.uri.path,
            '/update-required',
          );
          expect(find.byType(UpdateRequiredScreen), findsOneWidget);
        }
      }
      maintenanceNotifier.markDown();
      appRouter.go('/maintenance');
      await tester.pumpAndSettle();
      expect(find.byType(UpdateRequiredScreen), findsOneWidget);
      maintenanceNotifier.markUp();
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(find.byType(UpdateRequiredScreen), findsOneWidget);
      expect(updateRequiredNotifier.value, isTrue);
      await tester.pumpWidget(const SizedBox.shrink());
      await tester.pump(const Duration(seconds: 3));
    },
  );
}
