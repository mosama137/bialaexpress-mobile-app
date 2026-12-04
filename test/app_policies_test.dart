import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:lottie/lottie.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus_platform_interface/package_info_data.dart';
import 'package:package_info_plus_platform_interface/package_info_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/api_client.dart';
import 'package:tawseel/core/network/installed_app_headers.dart';
import 'package:tawseel/core/network/map_dio_error.dart';
import 'package:tawseel/core/network/maintenance_notifier.dart';
import 'package:tawseel/core/network/update_required_notifier.dart';
import 'package:tawseel/core/services/coverage_controller.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/storage/token_storage.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/core/tour/app_tour_mixin.dart';
import 'package:tawseel/core/tour/app_tour_step.dart';
import 'package:tawseel/core/tour/app_tour_tooltip.dart';
import 'package:tawseel/core/widgets/coverage_banner.dart';
import 'package:tawseel/core/widgets/coverage_check_host.dart';
import 'package:tawseel/core/widgets/coverage_check_screen.dart';
import 'package:tawseel/core/widgets/app_logo.dart';
import 'package:tawseel/core/widgets/update_required_screen.dart';
import 'package:tawseel/features/customer_history/data/datasources/order_remote_datasource.dart';
import 'package:tawseel/features/driver_home/data/active_order_store.dart';
import 'package:tawseel/features/driver_home/presentation/cubit/driver_session_cubit.dart';

class _Tokens extends Fake implements TokenStorage {
  String? access = 'test-access';
  String? refresh = 'test-refresh';
  int clears = 0;
  int writes = 0;
  @override
  Future<String?> getToken() async => access;
  @override
  Future<String?> getRefreshToken() async => refresh;
  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    writes++;
    access = accessToken;
    refresh = refreshToken;
  }

  @override
  Future<void> clearToken() async {
    clears++;
    access = refresh = null;
  }
}

class _PackageReader extends PackageInfoPlatform {
  String version = '2.3.4';
  int reads = 0;
  Completer<void>? wait;
  final called = Completer<void>();
  @override
  Future<PackageInfoData> getAll({String? baseUrl}) async {
    reads++;
    if (!called.isCompleted) called.complete();
    await wait?.future;
    return PackageInfoData(
      appName: 'Test',
      packageName: 'test.mobile',
      version: version,
      buildNumber: '87',
      buildSignature: '',
    );
  }
}

class _DriverSession extends Mock implements DriverSessionCubit {}

class _ActiveOrders extends Mock implements ActiveOrderStore {}

class _StreamingLocation extends ForegroundLocation {
  final started = Completer<void>();
  int cancellations = 0;
  late final stream = StreamController<Position>(
    onListen: () => started.complete(),
    onCancel: () => cancellations++,
  );
  @override
  Stream<Position> positions([
    LocationAccuracy accuracy = LocationAccuracy.medium,
    bool forceLocationManager = false,
  ]) => stream.stream;
  @override
  Future<bool> isEnabled() async => true;
  @override
  Future<LocationPermission> permission() async =>
      LocationPermission.whileInUse;
  @override
  Future<LocationAccuracyStatus> locationAccuracy() async =>
      LocationAccuracyStatus.precise;
}

class _StagedStreamingLocation extends ForegroundLocation {
  _StagedStreamingLocation(this._onStage, {this.enabled = true});

  final Stream<Position> Function(
    int index,
    LocationAccuracy accuracy,
    bool forceLocationManager,
  )
  _onStage;
  final bool enabled;
  final List<(LocationAccuracy, bool)> calls = [];

  @override
  Stream<Position> positions([
    LocationAccuracy accuracy = LocationAccuracy.medium,
    bool forceLocationManager = false,
  ]) {
    final index = calls.length;
    calls.add((accuracy, forceLocationManager));
    return _onStage(index, accuracy, forceLocationManager);
  }

  @override
  Future<bool> isEnabled() async => enabled;
  @override
  Future<LocationPermission> permission() async =>
      LocationPermission.whileInUse;
  @override
  Future<LocationAccuracyStatus> locationAccuracy() async =>
      LocationAccuracyStatus.precise;
}

class _Location extends Mock implements ForegroundLocation {}

class _CoverageAssets extends CachingAssetBundle {
  @override
  Future<ByteData> load(String key) async {
    if (key == 'AssetManifest.bin') {
      return const StandardMessageCodec().encodeMessage(<String, Object>{})!;
    }
    if (key != 'assets/lottie/Map location on smartphone.json' &&
        key != 'assets/images/logo.webp') {
      throw StateError(
        'Only the location illustration and app logo are allowed in this test',
      );
    }
    return ByteData.sublistView(File(key).readAsBytesSync());
  }
}

class _NoNetwork extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) =>
      throw StateError('Policy tests must never access a real server');
}

class _Server implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  bool disabled = false;
  bool offline = false;
  String coverage = 'AVAILABLE';
  String? orderError;
  String? probeError;
  String? dateHeader;
  Completer<void>? probeWait;
  final probeCalled = Completer<void>();
  bool requireRefresh = false;
  int refreshStatus = 200;
  String? refreshError;
  bool refreshOffline = false;
  bool malformedRefresh = false;
  Completer<void>? refreshWait;
  final refreshCalled = Completer<void>();

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? stream,
    Future<void>? cancel,
  ) async {
    requests.add(options);
    if (offline) {
      throw DioException(
        requestOptions: options,
        type: DioExceptionType.connectionError,
      );
    }
    int status = 200;
    Object body = {
      'success': true,
      'data': {'orderId': 7},
    };
    if (requireRefresh &&
        options.path == '/auth/user' &&
        options.headers['Authorization'] != 'Bearer refreshed-access') {
      status = 401;
      body = {'success': false, 'error': 'UNAUTHORIZED'};
    } else if (requireRefresh && options.path == '/auth/refresh-token') {
      if (!refreshCalled.isCompleted) refreshCalled.complete();
      await refreshWait?.future;
      if (refreshOffline) {
        throw DioException(
          requestOptions: options,
          type: DioExceptionType.connectionError,
        );
      }
      status = refreshStatus;
      body = refreshError != null
          ? {
              'success': false,
              'error': refreshError,
              'message': refreshError == 'FORBIDDEN'
                  ? 'Invalid Token'
                  : 'Service error',
            }
          : {
              'success': true,
              'data': malformedRefresh
                  ? {}
                  : {
                      'accessToken': 'refreshed-access',
                      'refreshToken': 'refreshed-refresh',
                    },
            };
    } else if (options.path == '/client/coverage-check') {
      if ((options.data as Map).isEmpty) {
        if (!probeCalled.isCompleted) probeCalled.complete();
        await probeWait?.future;
        if (disabled) {
          body = _coverage('DISABLED');
        } else {
          status = probeError == null ? 400 : 503;
          body = {'success': false, 'error': probeError ?? 'LOCATION_REQUIRED'};
        }
      } else {
        body = _coverage(coverage);
      }
    } else if (options.path == '/order/client' &&
        options.method == 'POST' &&
        orderError != null) {
      status = switch (orderError) {
        'OUTSIDE_COVERAGE' => 403,
        'LOCATION_UNCERTAIN' => 422,
        'LOCATION_REQUIRED' => 400,
        _ => 503,
      };
      body = {'success': false, 'error': orderError};
    }
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        if (dateHeader != null) 'date': [dateHeader!],
      },
    );
  }

  Map<String, dynamic> _coverage(String status) => {
    'success': true,
    'data': {
      'status': status,
      'serviceAreaId': status == 'AVAILABLE' ? 'test-area' : null,
      'serviceAreaName': status == 'AVAILABLE' ? 'Test area' : null,
    },
  };

  List<RequestOptions> get orders => requests
      .where((r) => r.path == '/order/client' && r.method == 'POST')
      .toList();
  @override
  void close({bool force = false}) {}
}

Position _fix({
  double accuracy = 10,
  DateTime? timestamp,
  double longitude = 31,
}) => Position(
  latitude: 31,
  longitude: longitude,
  timestamp: timestamp ?? DateTime.now().toUtc(),
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: 0,
  headingAccuracy: 0,
  speed: 0,
  speedAccuracy: 0,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late StorageService storage;
  late _Location location;
  late _Server server;
  late ApiClient api;
  late CoverageController controller;
  late OrderRemoteDataSourceImpl orders;
  HttpOverrides? previousOverrides;
  late PackageInfoPlatform previousPackageReader;
  late _PackageReader packageReader;
  late _Tokens tokens;

  setUpAll(() {
    registerFallbackValue(Duration.zero);
  });

  setUp(() async {
    previousOverrides = HttpOverrides.current;
    HttpOverrides.global = _NoNetwork();
    debugDefaultTargetPlatformOverride = TargetPlatform.android;
    previousPackageReader = PackageInfoPlatform.instance;
    packageReader = _PackageReader();
    PackageInfoPlatform.instance = packageReader;
    dotenv.testLoad(fileInput: 'APP_TOKEN=test-only');
    SharedPreferences.setMockInitialValues({
      'user_role': 'customer',
      'user_id': 1,
    });
    storage = StorageService(await SharedPreferences.getInstance());
    getIt.registerSingleton<StorageService>(storage);
    getIt.registerSingleton<DriverSessionCubit>(_DriverSession());
    final activeOrders = _ActiveOrders();
    when(() => activeOrders.clear()).thenAnswer((_) async {});
    getIt.registerSingleton<ActiveOrderStore>(activeOrders);
    tokens = _Tokens();
    location = _Location();
    when(() => location.isEnabled()).thenAnswer((_) async => true);
    when(
      () => location.permission(),
    ).thenAnswer((_) async => LocationPermission.whileInUse);
    when(
      () => location.requestPermission(),
    ).thenAnswer((_) async => LocationPermission.whileInUse);
    when(
      () => location.locationAccuracy(),
    ).thenAnswer((_) async => LocationAccuracyStatus.precise);
    when(() => location.current()).thenAnswer((_) async => _fix());
    when(() => location.lastKnown()).thenAnswer((_) async => null);
    when(() => location.openAppSettings()).thenAnswer((_) async => true);
    when(() => location.openLocationSettings()).thenAnswer((_) async => true);
    server = _Server();
    api = ApiClient(tokens, storage);
    api.dio.httpClientAdapter = server;
    api.sessionDio.httpClientAdapter = server;
    controller = CoverageController(api, storage, location);
    orders = OrderRemoteDataSourceImpl(api, controller);
    updateRequiredNotifier.value = false;
    maintenanceNotifier.markUp();
  });

  tearDown(() async {
    try {
      controller.dispose();
    } catch (_) {}
    try {
      storage.dispose();
    } catch (_) {}
    try {
      api.dispose();
    } catch (_) {}
    try {
      api.dio.close(force: true);
    } catch (_) {}
    await getIt.reset();
    debugDefaultTargetPlatformOverride = null;
    HttpOverrides.global = previousOverrides;
    PackageInfoPlatform.instance = previousPackageReader;
    dotenv.clean();
    updateRequiredNotifier.value = false;
    maintenanceNotifier.markUp();
  });

  Future<GoRouter> pumpCoverageApp(
    WidgetTester tester, {
    String initial = '/customer/home',
    Widget? guidance,
  }) async {
    final observer = CoverageNavigationObserver();
    final router = GoRouter(
      initialLocation: initial,
      observers: [observer],
      routes: [
        for (final path in [
          '/splash',
          '/login',
          '/customer/home',
          '/customer/form',
          '/driver/home',
        ])
          GoRoute(
            path: path,
            builder: (_, _) => Scaffold(
              body: Column(
                children: [
                  Text(path),
                  const TextField(),
                  if (path == '/customer/home' && guidance != null) guidance,
                ],
              ),
            ),
          ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(
      MaterialApp.router(
        theme: ThemeData(splashFactory: NoSplash.splashFactory),
        routerConfig: router,
        builder: (_, child) => DefaultAssetBundle(
          bundle: _CoverageAssets(),
          child: CoverageCheckHost(
            controller: controller,
            router: router,
            navigationObserver: observer,
            child: child!,
          ),
        ),
      ),
    );
    await tester.pump();
    return router;
  }

  Future<void> settleCoverage(
    WidgetTester tester, {
    bool waitForPresentation = true,
  }) async {
    for (var i = 0; i < 100; i++) {
      await tester.pump(const Duration(milliseconds: 10));
      if (controller.status != CoverageStatus.checking) {
        if (waitForPresentation) {
          await tester.pump(const Duration(seconds: 3));
        }
        await tester.pump();
        return;
      }
    }
    fail('Coverage did not finish');
  }

  testWidgets('coverage presentation holds guidance until browsing resumes', (
    tester,
  ) async {
    final tours = AppTourService(await SharedPreferences.getInstance());
    getIt.registerSingleton<AppTourService>(tours);
    final target = GlobalKey();
    controller.start();
    final check = controller.check();
    await pumpCoverageApp(
      tester,
      guidance: Column(
        children: [
          SizedBox(key: target, width: 100, height: 100),
          AppTourTrigger(
            tourId: 'coverage_guidance',
            steps: () => [
              AppTourStep(
                targetKey: target,
                title: 'Guidance',
                description: 'Test',
              ),
            ],
          ),
        ],
      ),
    );
    await settleCoverage(tester);
    await check;
    for (var i = 0; i < 20; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.text('بنوصّل لحد عندك'), findsOneWidget);
    expect(find.byType(AppTourTooltip), findsNothing);
    expect(tours.isCompleted('coverage_guidance'), isFalse);
    await tester.ensureVisible(find.text('متابعة التصفح'));
    await tester.tap(find.text('متابعة التصفح'));
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(AppTourTooltip), findsOneWidget);
    await tester.tap(find.text('تخطي'));
    await tester.pumpAndSettle();
    expect(tours.isCompleted('coverage_guidance'), isTrue);
    expect(server.orders, isEmpty);
    expect(tester.takeException(), isNull);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('forced update uses the app logo and keeps its blocking action', (
    tester,
  ) async {
    final bundle = _CoverageAssets();
    await tester.pumpWidget(
      MaterialApp(
        home: DefaultAssetBundle(
          bundle: bundle,
          child: const UpdateRequiredScreen(),
        ),
      ),
    );
    await tester.runAsync(
      () => precacheImage(
        AssetImage('assets/images/logo.webp', bundle: bundle),
        tester.element(find.byType(AppLogo)),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.byType(AppLogo), findsOneWidget);
    expect(find.byIcon(Icons.system_update_rounded), findsNothing);
    expect(find.text('تحديث الآن'), findsOneWidget);
    expect(tester.widget<PopScope>(find.byType(PopScope)).canPop, isFalse);
    expect(tester.takeException(), isNull);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'checking presentation holds briefly without delaying the result',
    (tester) async {
      await pumpCoverageApp(tester);
      final check = controller.check();
      await settleCoverage(tester, waitForPresentation: false);
      await check;
      expect(controller.status, CoverageStatus.available);
      expect(find.text('بنشوف الخدمة عندك'), findsOneWidget);
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
      expect(find.text('بنوصّل لحد عندك'), findsOneWidget);
      expect(server.orders, isEmpty);
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets('slow checks do not acquire another minimum presentation delay', (
    tester,
  ) async {
    final position = Completer<Position>();
    when(() => location.current()).thenAnswer((_) => position.future);
    await pumpCoverageApp(tester);
    final check = controller.check();
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(find.text('بنشوف الخدمة عندك'), findsOneWidget);
    position.complete(_fix());
    await settleCoverage(tester, waitForPresentation: false);
    await check;
    await tester.pump();
    expect(find.text('بنوصّل لحد عندك'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('startup, login and resume never check coverage', (tester) async {
    final router = await pumpCoverageApp(tester, initial: '/splash');
    controller.onLifecycleState(AppLifecycleState.paused);
    controller.onLifecycleState(AppLifecycleState.resumed);
    await tester.pump();
    expect(server.requests, isEmpty);
    router.go('/login');
    await tester.pump();
    expect(server.requests, isEmpty);
    await storage.setUserRole('driver');
    await tester.pump();
    await storage.setUserRole('customer');
    await tester.pump();
    expect(server.requests, isEmpty);
    router.go('/customer/home');
    await tester.pump();
    await tester.pump();
    expect(server.requests, isEmpty);
    expect(find.byType(CoverageCheckScreen), findsNothing);
    expect(find.text('/customer/home'), findsOneWidget);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('disabled coverage and captain sessions never ask for location', (
    tester,
  ) async {
    await storage.setUserRole('driver');
    final router = await pumpCoverageApp(tester, initial: '/driver/home');
    await tester.pump();
    expect(server.requests, isEmpty);
    expect(find.byType(CoverageCheckScreen), findsNothing);
    server.disabled = true;
    router.go('/login');
    await tester.pump();
    await storage.setUserRole('customer');
    await tester.pump();
    expect(server.requests, isEmpty);
    router.go('/customer/home');
    await tester.pump();
    await settleCoverage(tester);
    await tester.pump();
    await tester.pump();
    expect(find.byType(CoverageCheckScreen), findsNothing);
    verifyNever(() => location.requestPermission());
    verifyNever(() => location.current());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'checkout screen preserves form and consumes ordinary/predictive back',
    (tester) async {
      server.disabled = true;
      final router = await pumpCoverageApp(tester);
      await settleCoverage(tester);
      await tester.pump();
      unawaited(router.push('/customer/form'));
      await tester.pumpAndSettle();
      await tester.enterText(find.byType(TextField), 'preserved request');
      final position = Completer<Position>();
      when(() => location.current()).thenAnswer((_) => position.future);
      server.disabled = false;
      int? orderId;
      final submission = orders
          .createOrder({'orderType': 'SHIPPING'})
          .then((value) => orderId = value);
      await tester.pump(const Duration(milliseconds: 10));
      await tester.pump();
      await tester.pump();
      expect(find.text('بنشوف الخدمة عندك'), findsOneWidget);
      expect(server.orders, isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pump();
      expect(router.canPop(), isTrue);
      final formContext = tester.element(find.byType(TextField));
      expect(ModalRoute.of(formContext)!.popGestureEnabled, isFalse);
      const codec = StandardMethodCodec();
      Future<void> backEvent(String method, [Object? arguments]) async {
        final done = Completer<void>();
        tester.binding.defaultBinaryMessenger.handlePlatformMessage(
          'flutter/backgesture',
          codec.encodeMethodCall(MethodCall(method, arguments)),
          (_) => done.complete(),
        );
        await done.future;
      }

      await backEvent('startBackGesture', {
        'touchOffset': [0.0, 100.0],
        'progress': 0.0,
        'swipeEdge': 0,
      });
      await backEvent('commitBackGesture');
      await tester.pump();
      expect(router.canPop(), isTrue);
      position.complete(_fix());
      await settleCoverage(tester, waitForPresentation: false);
      await submission;
      expect(orderId, 7);
      expect(server.orders, hasLength(1));
      await tester.pumpAndSettle();
      expect(find.byType(CoverageCheckScreen), findsNothing);
      expect(find.text('preserved request'), findsOneWidget);
      expect(
        ModalRoute.of(formContext)!.popDisposition,
        RoutePopDisposition.pop,
      );
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'outside screen retry succeeds without replaying the rejected order',
    (tester) async {
      server.disabled = true;
      await pumpCoverageApp(tester);
      await settleCoverage(tester);
      server.disabled = false;
      server.coverage = 'OUTSIDE_COVERAGE';
      final blocked = expectLater(
        orders.createOrder({'orderType': 'SHOPPING'}),
        throwsA(isA<CoverageBlocked>()),
      );
      await settleCoverage(tester);
      await blocked;
      await tester.pump();
      await tester.pump();
      expect(find.text('خارج نطاق الخدمة'), findsOneWidget);
      expect(
        find.text('الطلب مش متاح من موقعك الحالي، لكن تقدر تتصفح.'),
        findsOneWidget,
      );
      expect(server.orders, isEmpty);
      server.coverage = 'AVAILABLE';
      await tester.ensureVisible(find.text('إعادة المحاولة'));
      await tester.tap(find.text('إعادة المحاولة'));
      await settleCoverage(tester);
      await tester.pump();
      await tester.pump(const Duration(seconds: 2));
      expect(find.text('بنوصّل لحد عندك'), findsOneWidget);
      expect(server.orders, isEmpty);
      await tester.binding.handlePopRoute();
      await tester.pump();
      await tester.pump();
      expect(find.byType(CoverageCheckScreen), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'blocking app gates and logout hide coverage and defer new checks',
    (tester) async {
      server.coverage = 'OUTSIDE_COVERAGE';
      await pumpCoverageApp(tester);
      final check = controller.check(fresh: true);
      await settleCoverage(tester, waitForPresentation: false);
      await check;
      await tester.pump();
      await tester.pump();
      for (final gate in ['update', 'maintenance']) {
        if (gate == 'update') {
          updateRequiredNotifier.value = true;
        } else {
          maintenanceNotifier.markDown();
        }
        await tester.pump();
        await tester.pump();
        expect(find.byType(CoverageCheckScreen), findsNothing);
        final count = server.requests.length;
        controller.onLifecycleState(AppLifecycleState.paused);
        controller.onLifecycleState(AppLifecycleState.resumed);
        await tester.pump();
        expect(server.requests, hasLength(count));
        updateRequiredNotifier.value = false;
        maintenanceNotifier.markUp();
        await settleCoverage(tester);
        await tester.pump();
        await tester.pump();
        expect(find.byType(CoverageCheckScreen), findsOneWidget);
      }
      storage.beginLogout();
      await tester.pump();
      await tester.pump();
      expect(find.byType(CoverageCheckScreen), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets('permission sheet inactive state survives host refresh', (
    tester,
  ) async {
    final permission = Completer<LocationPermission>();
    when(
      () => location.permission(),
    ).thenAnswer((_) async => LocationPermission.denied);
    when(
      () => location.requestPermission(),
    ).thenAnswer((_) => permission.future);
    final router = await pumpCoverageApp(tester);
    final check = controller.check(fresh: true);
    await tester.pump(const Duration(milliseconds: 10));
    controller.onLifecycleState(AppLifecycleState.inactive);
    unawaited(router.push('/customer/form'));
    await tester.pump();
    permission.complete(LocationPermission.whileInUse);
    await settleCoverage(tester);
    await check;
    expect(controller.status, CoverageStatus.available);
    await tester.pump();
    verify(() => location.requestPermission()).called(1);
    verify(() => location.current()).called(1);
    debugDefaultTargetPlatformOverride = null;
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('location-off screen has honest settings guidance: $platform', (
      tester,
    ) async {
      debugDefaultTargetPlatformOverride = platform;
      when(() => location.isEnabled()).thenAnswer((_) async => false);
      await pumpCoverageApp(tester);
      final check = controller.check(fresh: true);
      await settleCoverage(tester);
      await check;
      await tester.pump();
      await tester.pump();
      expect(find.text('فعّل خدمة الموقع'), findsOneWidget);
      expect(find.text('إعادة المحاولة'), findsOneWidget);
      expect(find.text('فتح إعدادات الموقع'), findsNothing);
      expect(find.text('فتح إعدادات التطبيق'), findsNothing);
      await tester.ensureVisible(find.text('إعادة المحاولة'));
      await tester.tap(find.text('إعادة المحاولة'));
      await settleCoverage(tester);
      if (platform == TargetPlatform.android) {
        verify(() => location.openLocationSettings()).called(1);
        verifyNever(() => location.openAppSettings());
      } else {
        expect(
          find.textContaining('الخصوصية والأمان > خدمات الموقع'),
          findsOneWidget,
        );
        verifyNever(() => location.openLocationSettings());
        verify(() => location.openAppSettings()).called(1);
      }
      when(() => location.isEnabled()).thenAnswer((_) async => true);
      controller.onLifecycleState(AppLifecycleState.paused);
      controller.onLifecycleState(AppLifecycleState.resumed);
      await settleCoverage(tester);
      expect(controller.status, CoverageStatus.available);
      expect(server.orders, isEmpty);
      debugDefaultTargetPlatformOverride = null;
    });
  }

  testWidgets(
    'location-off order remains pending until location returns, then posts automatically',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      when(() => location.isEnabled()).thenAnswer((_) async => false);
      await pumpCoverageApp(tester);
      final submission = orders.createOrder({'orderType': 'SHOPPING'});
      await settleCoverage(tester);
      await tester.pump();
      expect(find.text('فعّل خدمة الموقع'), findsOneWidget);
      expect(controller.orderFlowActive, isTrue);
      expect(server.orders, isEmpty);

      await tester.tap(find.text('إعادة المحاولة'));
      await settleCoverage(tester);
      await tester.pump();
      verify(() => location.openLocationSettings()).called(1);

      when(() => location.isEnabled()).thenAnswer((_) async => true);
      controller.onLifecycleState(AppLifecycleState.paused);
      controller.onLifecycleState(AppLifecycleState.resumed);
      await settleCoverage(tester);
      await submission;
      expect(server.orders, hasLength(1));
      await tester.pumpAndSettle();
      expect(find.byType(CoverageCheckScreen), findsNothing);
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets('compact coverage keeps actions visible and callbacks unchanged', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
    await tester.runAsync(() async {
      final font = FontLoader('Cairo')
        ..addFont(rootBundle.load('assets/fonts/Cairo-Variable.ttf'));
      await font.load();
    });
    for (final ordering in [false, true]) {
      for (final status in CoverageStatus.values) {
        var retries = 0;
        var continues = 0;
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: DefaultAssetBundle(
              bundle: _CoverageAssets(),
              child: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 640),
                  padding: EdgeInsets.only(top: 24, bottom: 24),
                  viewPadding: EdgeInsets.only(top: 24, bottom: 24),
                  disableAnimations: true,
                ),
                child: CoverageCheckScreen(
                  status: status,
                  ordering: ordering,
                  showLocationGuidance:
                      status == CoverageStatus.checking && ordering,
                  onRetry: () => retries++,
                  onContinue: () => continues++,
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('نطاق الخدمة'), findsNothing);
        expect(find.byIcon(Icons.privacy_tip_outlined), findsNothing);
        expect(
          find.text(
            'موقعك للفحص فقط، بدون تتبّع بالخلفية.\nعنوان التوصيل بتكتبه بنفسك.',
          ),
          findsNothing,
        );
        final primary = find.byType(FilledButton);
        final secondary = find.byType(TextButton);
        if (status == CoverageStatus.checking) {
          expect(primary, findsNothing);
          if (ordering) {
            expect(secondary, findsOneWidget);
            expect(
              find.text(
                'يرجى التوجه إلى نافذة تطل على الشارع أو إلى مكان مفتوح لتحسين دقة الموقع. سنواصل المحاولة.',
              ),
              findsOneWidget,
            );
          } else {
            expect(secondary, findsNothing);
          }
          continue;
        }
        expect(primary.hitTestable(), findsOneWidget, reason: '$status');
        final bounds = tester.getRect(primary);
        expect(bounds.top, greaterThanOrEqualTo(24));
        expect(bounds.bottom, lessThanOrEqualTo(616));
        expect(bounds.height, greaterThanOrEqualTo(48));
        await tester.tap(primary);
        final allowed =
            status == CoverageStatus.available ||
            status == CoverageStatus.disabled;
        if (allowed && ordering) {
          expect(tester.widget<FilledButton>(primary).onPressed, isNull);
          expect(find.text('جارٍ إرسال الطلب...'), findsOneWidget);
          continue;
        }
        // Closed reception is dismiss-only: no retry button, the primary
        // button continues like the allowed states.
        final continuesOnly =
            allowed || status == CoverageStatus.receptionClosed;
        expect(retries, continuesOnly ? 0 : 1);
        expect(continues, continuesOnly ? 1 : 0);
        if (continuesOnly) {
          expect(secondary, findsNothing);
        } else {
          expect(
            find.text(ordering ? 'العودة إلى الطلب' : 'متابعة التصفح'),
            findsOneWidget,
          );
          expect(secondary.hitTestable(), findsOneWidget);
          await tester.tap(secondary);
          expect(continues, 1);
        }
        expect(tester.takeException(), isNull, reason: '$status');
      }
    }
    await tester.pumpWidget(const SizedBox.shrink());
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets(
    'coverage screens fit narrow RTL large text and render local Lottie',
    (tester) async {
      tester.view.physicalSize = const Size(320, 640);
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetPhysicalSize);
      addTearDown(tester.view.resetDevicePixelRatio);
      for (final status in CoverageStatus.values) {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(splashFactory: NoSplash.splashFactory),
            home: DefaultAssetBundle(
              bundle: _CoverageAssets(),
              child: MediaQuery(
                data: const MediaQueryData(
                  size: Size(320, 640),
                  textScaler: TextScaler.linear(2),
                  disableAnimations: true,
                ),
                child: CoverageCheckScreen(
                  status: status,
                  onRetry: () {},
                  onContinue: () {},
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull, reason: '$status');
        if (status == CoverageStatus.checking) {
          expect(find.byType(Lottie), findsOneWidget);
          final animation = tester.widget<Lottie>(find.byType(Lottie));
          expect(animation.animate, isFalse);
          expect(animation.repeat, isFalse);
          expect(animation.composition, isNotNull);
          expect(
            animation.composition!.duration.inMilliseconds,
            closeTo(2000, 1),
          );
          expect(animation.composition!.images, isEmpty);
        }
      }
      final composition = await tester.runAsync(
        () => LottieComposition.fromByteData(
          ByteData.sublistView(
            File(
              'assets/lottie/Map location on smartphone.json',
            ).readAsBytesSync(),
          ),
        ),
      );
      expect(composition!.layers, isNotEmpty);
      await tester.pumpWidget(
        MaterialApp(
          home: DefaultAssetBundle(
            bundle: _CoverageAssets(),
            child: CoverageCheckScreen(
              status: CoverageStatus.checking,
              onRetry: () {},
              onContinue: () {},
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      final animation = tester.widget<Lottie>(find.byType(Lottie));
      expect(animation.animate, isTrue);
      expect(animation.repeat, isTrue);
      expect(animation.composition, isNotNull);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      debugDefaultTargetPlatformOverride = null;
    },
  );

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    test('installed metadata on BOTH transports: $platform', () async {
      debugDefaultTargetPlatformOverride = platform;
      await api.dio.get('/auth/app-check');
      await api.sessionDio.post(
        '/auth/refresh-token',
        data: {'refreshToken': 'test-only'},
      );
      for (final request in server.requests) {
        expect(request.headers['x-app-kind'], 'mobile');
        expect(
          request.headers['x-app-platform'],
          platform == TargetPlatform.iOS ? 'ios' : 'android',
        );
        expect(request.headers['x-app-version'], '2.3.4');
        expect(request.headers['x-app-build'], '87');
      }
    });
  }

  test(
    'invalid native metadata does not poison later requests or force an update',
    () async {
      packageReader.version = 'bad';
      for (final transport in [api.dio, api.sessionDio]) {
        await expectLater(
          transport.get('/auth/app-check'),
          throwsA(
            isA<DioException>().having(
              (error) => mapDioError(error),
              'message',
              InstalledAppHeaders.unavailableMessage,
            ),
          ),
        );
      }
      expect(
        (await controller.check()).status,
        CoverageStatus.metadataUnavailable,
      );
      expect(server.requests, isEmpty);
      expect(storage.getUserRole(), 'customer');
      expect(updateRequiredNotifier.value, isFalse);
      expect(packageReader.reads, 3);
      packageReader.version = '2.3.4';
      await api.sessionDio.post('/auth/refresh-token');
      expect(server.requests.last.headers['x-app-version'], '2.3.4');
      expect(packageReader.reads, 4);
      await api.dio.get('/auth/app-check');
      expect(
        packageReader.reads,
        4,
        reason: 'Only validated results are cached',
      );
    },
  );

  test(
    'concurrent metadata failure completes both transports and retries uncached',
    () async {
      packageReader.version = 'bad';
      final release = Completer<void>();
      packageReader.wait = release;
      final first = expectLater(
        api.dio.get('/auth/app-check'),
        throwsA(isA<DioException>()),
      );
      final second = expectLater(
        api.sessionDio.get('/auth/app-check'),
        throwsA(isA<DioException>()),
      );
      await packageReader.called.future;
      await Future<void>.delayed(const Duration(milliseconds: 10));
      release.complete();
      await Future.wait([first, second]);
      expect(packageReader.reads, 1);
      expect(server.requests, isEmpty);
      packageReader.version = '2.3.4';
      await api.dio.get('/auth/app-check');
      expect(packageReader.reads, 2);
      expect(server.requests.single.headers['x-app-version'], '2.3.4');
      expect(updateRequiredNotifier.value, isFalse);
    },
  );

  test(
    'disabled restoration probe sends {} and never touches location',
    () async {
      server.disabled = true;
      controller.start();
      expect((await controller.check()).status, CoverageStatus.disabled);
      expect(server.requests.single.data, isEmpty);
      verifyNever(() => location.isEnabled());
      verifyNever(() => location.requestPermission());
      await orders.createOrder({'orderType': 'SHOPPING'});
      expect(server.orders.single.data.containsKey('location'), isFalse);
    },
  );

  test(
    'session and role changes never start a check; explicit checks stay customer-only',
    () async {
      await storage.setUserRole('driver');
      controller.start();
      await Future<void>.delayed(Duration.zero);
      expect(server.requests, isEmpty);
      server.disabled = true;
      await storage.setUserRole('customer');
      await Future<void>.delayed(Duration.zero);
      expect(server.requests, isEmpty);
      expect(controller.status, CoverageStatus.idle);
      expect((await controller.check()).status, CoverageStatus.disabled);
      expect(server.requests, hasLength(1));
      await storage.setUserRole('driver');
      await Future<void>.delayed(Duration.zero);
      controller.setForeground(true);
      expect(controller.status, CoverageStatus.idle);
      expect(server.requests, hasLength(1));
    },
  );

  test('concurrent checks deduplicate permission prompts and fixes', () async {
    final permission = Completer<LocationPermission>();
    when(
      () => location.permission(),
    ).thenAnswer((_) async => LocationPermission.denied);
    when(
      () => location.requestPermission(),
    ).thenAnswer((_) => permission.future);
    final first = controller.check();
    final second = controller.check(prompt: true);
    await Future<void>.delayed(const Duration(milliseconds: 10));
    permission.complete(LocationPermission.whileInUse);
    expect((await first).allowed, isTrue);
    expect((await second).allowed, isTrue);
    verify(() => location.requestPermission()).called(1);
    verify(() => location.current()).called(1);
  });

  test(
    'every SHOPPING and SHIPPING submission obtains a new fix, never persists it in the form',
    () async {
      var fixes = 0;
      when(
        () => location.current(),
      ).thenAnswer((_) async => _fix(longitude: 31 + (++fixes / 100)));
      await controller.check();
      for (final type in ['SHOPPING', 'SHIPPING']) {
        final form = <String, dynamic>{
          'orderType': type,
          'receiverName': 'Test',
        };
        expect(await orders.createOrder(form), 7);
        expect(form.containsKey('location'), isFalse);
        final payload = server.orders.last.data as Map;
        expect(payload['orderType'], type);
        expect(payload['location']['longitude'], 31 + fixes / 100);
        expect(
          payload['location'].keys,
          unorderedEquals(['latitude', 'longitude', 'accuracy', 'capturedAt']),
        );
      }
      expect(fixes, 3);
    },
  );

  test(
    'allowed order sends immediately without waiting for confirmation',
    () async {
      server.disabled = true;
      final submission = orders.createOrder({'orderType': 'SHOPPING'});
      expect(await submission, 7);
      expect(controller.orderFlowActive, isFalse);
      expect(server.orders, hasLength(1));
    },
  );

  test('cancelling a pending order aborts before the POST', () async {
    when(() => location.isEnabled()).thenAnswer((_) async => false);
    final submission = orders.createOrder({'orderType': 'SHOPPING'});
    for (
      var i = 0;
      i < 1000 && controller.status != CoverageStatus.locationOff;
      i++
    ) {
      await Future<void>.delayed(const Duration(milliseconds: 1));
    }
    expect(controller.orderFlowActive, isTrue);

    controller.cancelOrder();
    await expectLater(submission, throwsA(isA<CoverageOrderCancelled>()));
    expect(controller.orderFlowActive, isFalse);
    expect(server.orders, isEmpty);
  });

  test(
    'submit waits for an in-flight check, then obtains its own fresh fix',
    () async {
      final pending = Completer<Position>();
      var fixes = 0;
      when(() => location.current()).thenAnswer(
        (_) =>
            ++fixes == 1 ? pending.future : Future.value(_fix(longitude: 32)),
      );
      final login = controller.check();
      final submit = orders.createOrder({'orderType': 'SHIPPING'});
      await Future<void>.delayed(const Duration(milliseconds: 10));
      pending.complete(_fix(longitude: 31));
      await login;
      await submit;
      expect(fixes, 2);
      expect(server.orders.single.data['location']['longitude'], 32);
    },
  );

  for (final status in ['OUTSIDE_COVERAGE', 'LOCATION_UNCERTAIN', 'UNKNOWN']) {
    test(
      '$status cannot submit, but browsing/existing-order requests remain available',
      () async {
        if (status == 'OUTSIDE_COVERAGE') {
          expect(CoverageStatus.outside.message, 'خارج نطاق الخدمة');
        }
        server.coverage = status;
        await expectLater(
          orders.createOrder({'orderType': 'SHOPPING'}),
          throwsA(isA<CoverageBlocked>()),
        );
        expect(server.orders, isEmpty);
        await api.dio.get('/order/client');
        await orders.cancelOrder(7);
        await api.dio.get('/client/cusomer-service');
        await api.dio.get('/auth/user');
        expect(updateRequiredNotifier.value, isFalse);
      },
    );
  }

  for (final permission in [
    LocationPermission.denied,
    LocationPermission.deniedForever,
  ]) {
    test('$permission blocks only creation with actionable state', () async {
      when(() => location.permission()).thenAnswer((_) async => permission);
      when(
        () => location.requestPermission(),
      ).thenAnswer((_) async => permission);
      final submission = orders.createOrder({'orderType': 'SHIPPING'});
      if (permission == LocationPermission.deniedForever) {
        await Future<void>.delayed(const Duration(milliseconds: 10));
        expect(controller.status, CoverageStatus.deniedForever);
        expect(controller.orderFlowActive, isTrue);
        controller.cancelOrder();
        await expectLater(submission, throwsA(isA<CoverageOrderCancelled>()));
      } else {
        await expectLater(submission, throwsA(isA<CoverageBlocked>()));
      }
      expect(
        controller.status,
        permission == LocationPermission.denied
            ? CoverageStatus.denied
            : CoverageStatus.deniedForever,
      );
      expect(server.orders, isEmpty);
      expect(controller.orderFlowActive, isFalse);
      verifyNever(() => location.current());
    });
  }

  test(
    'location off, fixes over API limits, future fixes and timeout are not outside coverage',
    () async {
      when(() => location.isEnabled()).thenAnswer((_) async => false);
      expect((await controller.check()).status, CoverageStatus.locationOff);
      when(() => location.isEnabled()).thenAnswer((_) async => true);
      when(
        () => location.current(),
      ).thenAnswer((_) async => _fix(accuracy: 2501));
      expect((await controller.check()).status, CoverageStatus.uncertain);
      for (final time in [
        DateTime.now().subtract(const Duration(minutes: 16)),
        DateTime.now().add(const Duration(minutes: 1)),
      ]) {
        when(
          () => location.current(),
        ).thenAnswer((_) async => _fix(timestamp: time));
        expect(
          (await controller.check()).status,
          CoverageStatus.locationRequired,
        );
      }
      when(() => location.current()).thenThrow(TimeoutException('test'));
      when(() => location.lastKnown()).thenAnswer((_) async => null);
      expect(
        (await controller.check()).status,
        CoverageStatus.locationRequired,
      );

      when(() => location.current()).thenAnswer(
        (_) async => _fix(
          accuracy: 2500,
          timestamp: DateTime.now().subtract(
            const Duration(minutes: 14, seconds: 59),
          ),
        ),
      );
      expect((await controller.check()).status, CoverageStatus.available);
    },
  );

  test(
    'stream timeout falls back to a fresh cached fix instead of rejecting',
    () async {
      when(() => location.current()).thenThrow(TimeoutException('test'));
      when(() => location.lastKnown()).thenAnswer((_) async => _fix());
      expect((await controller.check()).status, CoverageStatus.available);
      // A cached fix near both API limits is accepted by the client.
      when(() => location.lastKnown()).thenAnswer(
        (_) async => _fix(
          accuracy: 2500,
          timestamp: DateTime.now().subtract(
            const Duration(minutes: 14, seconds: 59),
          ),
        ),
      );
      expect((await controller.check()).status, CoverageStatus.available);
      // Accuracy beyond the API limit still rejects locally.
      when(
        () => location.lastKnown(),
      ).thenAnswer((_) async => _fix(accuracy: 2501));
      expect((await controller.check()).status, CoverageStatus.uncertain);
      // A stale cached fix still rejects instead of sending old coordinates.
      when(() => location.lastKnown()).thenAnswer(
        (_) async => _fix(
          timestamp: DateTime.now().subtract(const Duration(minutes: 16)),
        ),
      );
      expect(
        (await controller.check()).status,
        CoverageStatus.locationRequired,
      );
    },
  );

  test(
    'offline and server lookup failure are distinct; neither prompts nor gates navigation',
    () async {
      server.offline = true;
      expect((await controller.check()).status, CoverageStatus.offline);
      server.offline = false;
      server.probeError = 'COVERAGE_UNAVAILABLE';
      expect((await controller.check()).status, CoverageStatus.unavailable);
      verifyNever(() => location.requestPermission());
      expect(updateRequiredNotifier.value, isFalse);
      expect(maintenanceNotifier.isDown, isFalse);
    },
  );

  test(
    'retry after location required resolves pending order with real coordinates',
    () async {
      when(() => location.current()).thenThrow(TimeoutException('timeout'));
      when(() => location.lastKnown()).thenAnswer((_) async => null);
      controller.start();
      final submit = orders.createOrder({'orderType': 'SHOPPING'});
      for (
        var i = 0;
        i < 1000 && controller.status == CoverageStatus.checking;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      expect(controller.status, CoverageStatus.locationRequired);
      expect(controller.orderFlowActive, isTrue);

      when(() => location.current()).thenAnswer((_) async => _fix());
      await controller.retry();

      final order = await submit;
      expect(order, isNotNull);
      expect(server.orders, hasLength(1));
      expect(server.orders.first.data['location']['latitude'], 31.0);
      expect(server.orders.first.data['location']['longitude'], 31.0);
    },
  );

  test(
    'location required does not infinitely auto-retry and resolves when user retries',
    () async {
      var attempts = 0;
      when(() => location.current()).thenAnswer((_) async {
        if (++attempts == 1) {
          throw TimeoutException('timeout');
        }
        return _fix();
      });
      when(() => location.lastKnown()).thenAnswer((_) async => null);
      controller.start();
      final submit = orders.createOrder({'orderType': 'SHOPPING'});
      for (
        var i = 0;
        i < 1000 && controller.status == CoverageStatus.checking;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      expect(controller.status, CoverageStatus.locationRequired);
      await Future<void>.delayed(const Duration(milliseconds: 50));
      // Must stay paused on the retry screen rather than looping endlessly.
      expect(attempts, 1);
      expect(controller.orderFlowActive, isTrue);

      await controller.retry();
      final order = await submit;
      expect(order, isNotNull);
      expect(attempts, 2);
      expect(server.orders, hasLength(1));
      expect(server.orders.first.data['location']['latitude'], 31.0);
      expect(server.orders.first.data['location']['longitude'], 31.0);
    },
  );

  test(
    'staged acquisition tries medium, high, then low+forceLocationManager and succeeds on fallback',
    () async {
      final staged = _StagedStreamingLocation((index, accuracy, forceLM) {
        if (index < 2) {
          return const Stream<Position>.empty();
        }
        return Stream<Position>.value(_fix(accuracy: 400));
      });

      final position = await staged.current();
      expect(position.accuracy, 400);
      expect(staged.calls, [
        (LocationAccuracy.medium, false),
        (LocationAccuracy.high, false),
        (LocationAccuracy.low, true),
      ]);
    },
  );

  test(
    'staged acquisition reports uncertain when all stages yield only inaccurate fixes',
    () async {
      final staged = _StagedStreamingLocation(
        (index, accuracy, forceLM) =>
            Stream<Position>.value(_fix(accuracy: 3800)),
      );

      await expectLater(
        staged.current(),
        throwsA(
          isA<CoverageBlocked>().having(
            (e) => e.status,
            'status',
            CoverageStatus.uncertain,
          ),
        ),
      );
      expect(staged.calls, [
        (LocationAccuracy.medium, false),
        (LocationAccuracy.high, false),
        (LocationAccuracy.low, true),
      ]);
    },
  );

  test(
    'GMS locationServicesDisabled while enabled advances to next stage with forceLocationManager',
    () async {
      final staged = _StagedStreamingLocation((index, accuracy, forceLM) {
        if (!forceLM) {
          return Stream<Position>.error(
            const LocationServiceDisabledException(),
          );
        }
        return Stream<Position>.value(_fix(accuracy: 120));
      }, enabled: true);

      final position = await staged.current();
      expect(position.accuracy, 120);
      expect(staged.calls.last, (LocationAccuracy.low, true));
    },
  );

  test(
    'reduced accuracy fails fast as uncertain and opens app settings on retry',
    () async {
      when(
        () => location.locationAccuracy(),
      ).thenAnswer((_) async => LocationAccuracyStatus.reduced);
      when(
        () => location.current(reducedAccuracy: true),
      ).thenThrow(const CoverageBlocked(CoverageStatus.uncertain));

      controller.start();
      final submit = orders.createOrder({'orderType': 'SHOPPING'});
      for (
        var i = 0;
        i < 1000 && controller.status == CoverageStatus.checking;
        i++
      ) {
        await Future<void>.delayed(const Duration(milliseconds: 1));
      }
      expect(controller.status, CoverageStatus.uncertain);
      expect(controller.orderFlowActive, isTrue);

      // Retrying while still reduced opens app settings so user can enable precise location.
      expect(await controller.retry(), isTrue);
      verify(() => location.openAppSettings()).called(1);

      // Returning from settings with precise location enabled resolves the pending order.
      controller.setForeground(false);
      when(
        () => location.locationAccuracy(),
      ).thenAnswer((_) async => LocationAccuracyStatus.precise);
      when(() => location.current()).thenAnswer((_) async => _fix());
      controller.setForeground(true);

      final order = await submit;
      expect(order, isNotNull);
      expect(server.orders, hasLength(1));
    },
  );

  test(
    'stream LocationServiceDisabledException and PermissionDeniedException are not swallowed',
    () async {
      when(
        () => location.current(),
      ).thenThrow(const LocationServiceDisabledException());
      expect((await controller.check()).status, CoverageStatus.locationOff);

      when(
        () => location.current(),
      ).thenThrow(const PermissionDeniedException('denied'));
      expect((await controller.check()).status, CoverageStatus.denied);
    },
  );

  test(
    'clock skew aligns live fix capturedAt using server Date header while rejecting stale fixes',
    () async {
      final realNow = DateTime.utc(2026, 12, 3, 10, 0, 0);
      // Device clock is 5 minutes fast -> offset = -5 minutes.
      final skewedDeviceNow = realNow.add(const Duration(minutes: 5));
      const offset = Duration(minutes: -5);

      // Network fix stamped by skewed device clock: aligned back to server time.
      final aligned = resolveCoverageCapturedAt(
        skewedDeviceNow,
        clockOffset: offset,
        now: skewedDeviceNow,
      );
      expect(aligned, realNow);

      // GPS satellite fix stamped with true UTC: accepted directly.
      final gpsAligned = resolveCoverageCapturedAt(
        realNow,
        clockOffset: offset,
        now: skewedDeviceNow,
      );
      expect(gpsAligned, realNow);

      // Truly stale fix (20 minutes old under both clocks): still rejected.
      final stale = resolveCoverageCapturedAt(
        realNow.subtract(const Duration(minutes: 20)),
        clockOffset: offset,
        now: skewedDeviceNow,
      );
      expect(stale, isNull);

      // End-to-end controller check with server Date header 10 minutes behind device clock.
      final serverTime = DateTime.now().toUtc().subtract(
        const Duration(minutes: 10),
      );
      const weekdays = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
      const months = [
        'Jan',
        'Feb',
        'Mar',
        'Apr',
        'May',
        'Jun',
        'Jul',
        'Aug',
        'Sep',
        'Oct',
        'Nov',
        'Dec',
      ];
      String two(int v) => v.toString().padLeft(2, '0');
      server.dateHeader =
          '${weekdays[serverTime.weekday - 1]}, ${two(serverTime.day)} ${months[serverTime.month - 1]} ${serverTime.year} ${two(serverTime.hour)}:${two(serverTime.minute)}:${two(serverTime.second)} GMT';
      when(
        () => location.lastKnown(clockOffset: any(named: 'clockOffset')),
      ).thenAnswer((_) async => null);
      when(
        () => location.current(
          reducedAccuracy: any(named: 'reducedAccuracy'),
          clockOffset: any(named: 'clockOffset'),
        ),
      ).thenAnswer((_) async => _fix(timestamp: DateTime.now().toUtc()));

      final decision = await controller.check();
      expect(decision.status, CoverageStatus.available);
      final sentAt = DateTime.parse(decision.location!['capturedAt'] as String);
      expect(sentAt.difference(serverTime).abs(), lessThan(const Duration(seconds: 5)));
    },
  );

  test(
    'logout fences an outstanding fix before coverage POST or order mutation',
    () async {
      final pending = Completer<Position>();
      when(() => location.current()).thenAnswer((_) => pending.future);
      controller.start();
      final submit = orders.createOrder({'orderType': 'SHOPPING'});
      final assertion = expectLater(submit, throwsA(isA<CoverageBlocked>()));
      await Future<void>.delayed(const Duration(milliseconds: 10));
      storage.beginLogout();
      pending.complete(_fix());
      await assertion;
      expect(controller.status, CoverageStatus.idle);
      expect(server.requests, hasLength(1));
      expect(server.orders, isEmpty);
    },
  );

  test(
    'account switch ignores a stale response and checks the new session',
    () async {
      final wait = Completer<void>();
      server.probeWait = wait;
      server.disabled = true;
      controller.start();
      final old = controller.check();
      await server.probeCalled.future;
      await storage.saveUserProfile(
        userId: 2,
        fullName: 'Other',
        phoneNumber: 'test',
      );
      await storage.setUserRole('customer');
      wait.complete();
      expect((await old).status, CoverageStatus.sessionEnded);
      expect((await controller.check()).status, CoverageStatus.disabled);
      expect(server.requests, hasLength(2));
    },
  );

  test(
    'retry uses current device state rather than the previous warning',
    () async {
      when(() => location.isEnabled()).thenAnswer((_) async => false);
      expect((await controller.check()).status, CoverageStatus.locationOff);
      when(() => location.isEnabled()).thenAnswer((_) async => true);
      expect(await controller.retry(), isTrue);
      expect(controller.status, CoverageStatus.available);

      when(
        () => location.permission(),
      ).thenAnswer((_) async => LocationPermission.deniedForever);
      expect((await controller.check()).status, CoverageStatus.deniedForever);
      when(
        () => location.permission(),
      ).thenAnswer((_) async => LocationPermission.whileInUse);
      expect(await controller.retry(), isTrue);
      expect(controller.status, CoverageStatus.available);
      verify(() => location.current()).called(2);
      verifyNever(() => location.openAppSettings());
      verifyNever(() => location.openLocationSettings());
      expect(server.orders, isEmpty);
    },
  );

  test(
    'retry prompts again but opens settings only for permanent denial',
    () async {
      when(
        () => location.permission(),
      ).thenAnswer((_) async => LocationPermission.denied);
      when(
        () => location.requestPermission(),
      ).thenAnswer((_) async => LocationPermission.denied);
      await controller.check();
      expect(await controller.retry(), isTrue);
      expect(controller.status, CoverageStatus.denied);
      verify(() => location.requestPermission()).called(2);
      verifyNever(() => location.openAppSettings());

      when(
        () => location.requestPermission(),
      ).thenAnswer((_) async => LocationPermission.deniedForever);
      expect(await controller.retry(), isTrue);
      expect(controller.status, CoverageStatus.deniedForever);
      verify(() => location.requestPermission()).called(1);
      verify(() => location.openAppSettings()).called(1);
      verifyNever(() => location.openLocationSettings());
      verifyNever(() => location.current());
    },
  );

  test(
    'retry ignores repeated taps during the check and settings launch',
    () async {
      final probe = Completer<void>();
      server.probeWait = probe;
      when(() => location.isEnabled()).thenAnswer((_) async => false);
      final settings = Completer<bool>();
      final settingsCalled = Completer<void>();
      when(() => location.openLocationSettings()).thenAnswer((_) {
        settingsCalled.complete();
        return settings.future;
      });
      final first = controller.retry();
      await server.probeCalled.future;
      expect(await controller.retry(), isTrue);
      probe.complete();
      await settingsCalled.future;
      expect(await controller.retry(), isTrue);
      settings.complete(true);
      expect(await first, isTrue);
      expect(server.requests, hasLength(1));
      verify(() => location.openLocationSettings()).called(1);
      verifyNever(() => location.openAppSettings());
    },
  );

  test('logout fences a pending retry before settings can open', () async {
    controller.start();
    await controller.check();
    final enabled = Completer<bool>();
    final enabledCalled = Completer<void>();
    when(() => location.isEnabled()).thenAnswer((_) {
      enabledCalled.complete();
      return enabled.future;
    });
    final retry = controller.retry();
    await enabledCalled.future;
    storage.beginLogout();
    enabled.complete(false);
    expect(await retry, isTrue);
    expect(await controller.retry(), isTrue);
    expect(controller.status, CoverageStatus.idle);
    verifyNever(() => location.openAppSettings());
    verifyNever(() => location.openLocationSettings());
  });

  test(
    'settings return checks once without automatically re-prompting',
    () async {
      when(
        () => location.permission(),
      ).thenAnswer((_) async => LocationPermission.deniedForever);
      await controller.check();
      expect(await controller.openSettings(), isTrue);
      controller.setForeground(false);
      when(
        () => location.permission(),
      ).thenAnswer((_) async => LocationPermission.whileInUse);
      controller.setForeground(true);
      controller.setForeground(true);
      expect((await controller.check()).status, CoverageStatus.available);
      expect(server.requests, hasLength(3));
      verifyNever(() => location.requestPermission());
      verify(() => location.openAppSettings()).called(1);
    },
  );

  for (final code in [
    'OUTSIDE_COVERAGE',
    'LOCATION_REQUIRED',
    'LOCATION_UNCERTAIN',
    'COVERAGE_UNAVAILABLE',
  ]) {
    test(
      'final enforcement $code updates Arabic status, never forced update',
      () async {
        server.orderError = code;
        try {
          await orders.createOrder({'orderType': 'SHOPPING'});
          fail('Expected server enforcement');
        } on DioException catch (error) {
          expect(mapDioError(error), controller.status.message);
          expect(controller.status, isNot(CoverageStatus.available));
        }
        expect(updateRequiredNotifier.value, isFalse);
        expect(maintenanceNotifier.isDown, isFalse);
      },
    );
  }

  test(
    'background restoration waits for foreground before probing or prompting',
    () async {
      server.disabled = true;
      controller.start(foreground: false);
      expect((await controller.check()).allowed, isFalse);
      expect(server.requests, isEmpty);
      verifyNever(() => location.requestPermission());
      controller.setForeground(true);
      expect((await controller.check()).status, CoverageStatus.disabled);
      expect(server.requests, hasLength(1));
    },
  );

  test(
    'policy activation after a disabled banner is checked again before submit',
    () async {
      server.disabled = true;
      expect((await controller.check()).allowed, isTrue);
      server.disabled = false;
      server.coverage = 'OUTSIDE_COVERAGE';
      await expectLater(
        orders.createOrder({'orderType': 'SHIPPING'}),
        throwsA(isA<CoverageBlocked>()),
      );
      expect(server.orders, isEmpty);
      expect(controller.status, CoverageStatus.outside);
      verify(() => location.current()).called(1);
    },
  );

  test(
    'retry reports settings failures and does not schedule a return check',
    () async {
      when(
        () => location.permission(),
      ).thenAnswer((_) async => LocationPermission.deniedForever);
      await controller.check();
      when(
        () => location.openAppSettings(),
      ).thenThrow(StateError('native settings unavailable'));
      expect(await controller.retry(), isFalse);
      controller.setForeground(false);
      controller.setForeground(true);
      expect(server.requests, hasLength(2));
    },
  );

  test(
    'native acquisition ignores inaccurate fixes until a valid fix, then cancels',
    () async {
      for (final fail in [false, true]) {
        final native = _StreamingLocation();
        final acquisition = native.current();
        final assertion = fail
            ? expectLater(acquisition, throwsA(isA<StateError>()))
            : expectLater(acquisition, completion(isA<Position>()));
        await native.started.future;
        if (fail) {
          native.stream.addError(StateError('test location error'));
        } else {
          native.stream.add(_fix(accuracy: 3000));
          native.stream.add(_fix(accuracy: 2500));
        }
        await assertion;
        expect(native.cancellations, 1);
        expect(native.stream.hasListener, isFalse);
        await native.stream.close();
      }
    },
  );

  test(
    'native acquisition timeout cancels the stream, not just the Dart wait',
    () async {
      final native = _StreamingLocation();
      await expectLater(
        native.current(timeout: const Duration(milliseconds: 20)),
        throwsA(isA<TimeoutException>()),
      );
      expect(native.cancellations, 1);
      expect(native.stream.hasListener, isFalse);
      await native.stream.close();
    },
  );

  for (final invalidation in [
    'logout',
    'account switch',
    'background',
    'dispose',
  ]) {
    test(
      '$invalidation stops native acquisition and prevents a location POST',
      () async {
        controller.dispose();
        final native = _StreamingLocation();
        controller = CoverageController(api, storage, native);
        controller.start();
        final check = controller.check();
        await native.started.future;
        switch (invalidation) {
          case 'logout':
            storage.beginLogout();
          case 'account switch':
            await storage.saveUserProfile(
              userId: 2,
              fullName: 'Other',
              phoneNumber: 'test',
            );
          case 'background':
            controller.onLifecycleState(AppLifecycleState.paused);
          case 'dispose':
            controller.dispose();
        }
        expect((await check).allowed, isFalse);
        expect(native.cancellations, 1);
        expect(native.stream.hasListener, isFalse);
        expect(server.requests, hasLength(1));
        await native.stream.close();
        if (invalidation == 'dispose') {
          controller = CoverageController(api, storage, location);
        }
      },
    );
  }

  test(
    'permission-dialog inactive/resumed does not cancel or duplicate acquisition',
    () async {
      controller.dispose();
      final native = _StreamingLocation();
      controller = CoverageController(api, storage, native);
      controller.start();
      final check = controller.check();
      await native.started.future;
      controller.onLifecycleState(AppLifecycleState.inactive);
      controller.onLifecycleState(AppLifecycleState.resumed);
      expect(native.cancellations, 0);
      native.stream.add(_fix());
      expect((await check).status, CoverageStatus.available);
      expect(native.cancellations, 1);
      expect(server.requests, hasLength(2));
      await native.stream.close();
    },
  );

  for (final rejection in [
    (503, 'POLICY_UNAVAILABLE'),
    (503, 'SERVICE_UNAVAILABLE'),
    (403, 'FORBIDDEN'),
    (500, 'INTERNAL_SERVER_ERROR'),
    (429, 'RATE_LIMITED'),
    (403, 'OTHER_FORBIDDEN'),
  ]) {
    test(
      'refresh ${rejection.$2} propagates the actual error and retains the session',
      () async {
        server.requireRefresh = true;
        server.refreshStatus = rejection.$1;
        server.refreshError = rejection.$2;
        await expectLater(
          api.dio.get('/auth/user'),
          throwsA(
            isA<DioException>()
                .having((e) => e.response?.statusCode, 'status', rejection.$1)
                .having((e) => e.response?.data['error'], 'code', rejection.$2),
          ),
        );
        expect(tokens.access, 'test-access');
        expect(tokens.refresh, 'test-refresh');
        expect(tokens.writes, 0);
        expect(tokens.clears, 0);
        expect(storage.getUserRole(), 'customer');
        expect(storage.sessionGeneration, 0);
        expect(updateRequiredNotifier.value, rejection.$2 == 'FORBIDDEN');
        expect(
          maintenanceNotifier.isDown,
          rejection.$2 == 'SERVICE_UNAVAILABLE',
        );
        expect(server.requests, hasLength(2));
      },
    );
  }

  test(
    'offline/malformed refresh is retryable and later successful refresh resumes the request',
    () async {
      server.requireRefresh = true;
      server.refreshOffline = true;
      await expectLater(
        api.dio.get('/auth/user'),
        throwsA(
          isA<DioException>().having(
            (e) => e.type,
            'type',
            DioExceptionType.connectionError,
          ),
        ),
      );
      server.refreshOffline = false;
      server.malformedRefresh = true;
      await expectLater(
        api.dio.get('/auth/user'),
        throwsA(
          isA<DioException>().having(
            (e) => e.error,
            'error',
            'INVALID_REFRESH_RESPONSE',
          ),
        ),
      );
      expect(tokens.clears, 0);
      expect(tokens.writes, 0);
      expect(tokens.refresh, 'test-refresh');
      server.malformedRefresh = false;
      await api.dio.get('/auth/user');
      expect(tokens.access, 'refreshed-access');
      expect(tokens.refresh, 'refreshed-refresh');
      expect(tokens.writes, 1);
      expect(tokens.clears, 0);
    },
  );

  test('concurrent 401s share a failing refresh without logging out', () async {
    server.requireRefresh = true;
    server.refreshStatus = 503;
    server.refreshError = 'POLICY_UNAVAILABLE';
    final release = Completer<void>();
    server.refreshWait = release;
    final first = expectLater(
      api.dio.get('/auth/user'),
      throwsA(
        isA<DioException>().having(
          (e) => e.response?.statusCode,
          'status',
          503,
        ),
      ),
    );
    final second = expectLater(
      api.dio.get('/auth/user'),
      throwsA(
        isA<DioException>().having(
          (e) => e.response?.statusCode,
          'status',
          503,
        ),
      ),
    );
    await server.refreshCalled.future;
    await Future<void>.delayed(const Duration(milliseconds: 10));
    release.complete();
    await Future.wait([first, second]);
    expect(
      server.requests.where((r) => r.path == '/auth/refresh-token'),
      hasLength(1),
    );
    expect(tokens.clears, 0);
    expect(storage.getUserRole(), 'customer');
  });

  for (final rejection in [(401, 'UNAUTHORIZED'), (403, 'ACCOUNT_DISABLED')]) {
    test(
      'definitive refresh ${rejection.$2} still clears the rejected session',
      () async {
        server.requireRefresh = true;
        server.refreshStatus = rejection.$1;
        server.refreshError = rejection.$2;
        await expectLater(
          api.dio.get('/auth/user'),
          throwsA(isA<DioException>()),
        );
        expect(tokens.clears, 1);
        expect(tokens.access, isNull);
        expect(tokens.refresh, isNull);
        expect(storage.getUserRole(), isNull);
      },
    );
  }

  testWidgets(
    'iOS location-off banner retry opens app settings and keeps manual guidance',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
      when(() => location.isEnabled()).thenAnswer((_) async => false);
      await tester.runAsync(() => controller.check());
      getIt.registerSingleton<CoverageController>(controller);
      await tester.pumpWidget(
        MaterialApp(home: Scaffold(body: const CoverageBanner())),
      );
      expect(
        find.textContaining('الخصوصية والأمان > خدمات الموقع'),
        findsOneWidget,
      );
      expect(find.text('إعدادات الموقع'), findsNothing);
      expect(find.text('إعادة المحاولة'), findsOneWidget);
      await tester.runAsync(() async {
        await tester.tap(find.text('إعادة المحاولة'));
        await controller.check();
      });
      await settleCoverage(tester);
      verifyNever(() => location.openLocationSettings());
      verify(() => location.openAppSettings()).called(1);
      controller.onLifecycleState(AppLifecycleState.paused);
      when(() => location.isEnabled()).thenAnswer((_) async => true);
      await tester.runAsync(() async {
        controller.onLifecycleState(AppLifecycleState.resumed);
        expect((await controller.check()).status, CoverageStatus.available);
      });
      debugDefaultTargetPlatformOverride = null;
    },
  );

  testWidgets(
    'nonblocking RTL banner offers a single retry alongside browsing',
    (tester) async {
      debugDefaultTargetPlatformOverride = null;
      when(
        () => location.permission(),
      ).thenAnswer((_) async => LocationPermission.deniedForever);
      await tester.runAsync(() => controller.check());
      getIt.registerSingleton<CoverageController>(controller);
      var browsed = false;
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(splashFactory: NoSplash.splashFactory),
          home: Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: Column(
                children: [
                  const CoverageBanner(),
                  TextButton(
                    onPressed: () => browsed = true,
                    child: const Text('طلباتي'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.text('إعادة المحاولة'), findsOneWidget);
      expect(find.text('إعدادات الموقع'), findsNothing);
      await tester.runAsync(() async {
        await tester.tap(find.text('إعادة المحاولة'));
        await controller.check();
      });
      await settleCoverage(tester);
      verify(() => location.openAppSettings()).called(1);
      await tester.tap(find.text('طلباتي'));
      expect(browsed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('banner stays hidden before the first check', (tester) async {
    getIt.registerSingleton<CoverageController>(controller);
    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: CoverageBanner())),
    );
    expect(find.text(CoverageStatus.idle.message), findsNothing);
    expect(find.text('إعادة المحاولة'), findsNothing);
    debugDefaultTargetPlatformOverride = null;
  });

  testWidgets('all banners hide outside coverage but retain other warnings', (
    tester,
  ) async {
    await tester.runAsync(() => controller.check());
    getIt.registerSingleton<CoverageController>(controller);
    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CoverageBanner(showAvailable: false)),
      ),
    );
    expect(find.text(CoverageStatus.available.message), findsNothing);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: CoverageBanner())),
    );
    expect(find.text(CoverageStatus.available.message), findsOneWidget);

    await tester.pumpWidget(
      const MaterialApp(
        home: Scaffold(body: CoverageBanner(showAvailable: false)),
      ),
    );
    server.coverage = 'OUTSIDE_COVERAGE';
    await tester.runAsync(() => controller.check());
    await tester.pump();
    expect(find.text(CoverageStatus.outside.message), findsNothing);
    expect(find.text('إعادة المحاولة'), findsNothing);

    await tester.pumpWidget(
      const MaterialApp(home: Scaffold(body: CoverageBanner())),
    );
    expect(find.text(CoverageStatus.outside.message), findsNothing);
    expect(find.text('إعادة المحاولة'), findsNothing);

    when(
      () => location.permission(),
    ).thenAnswer((_) async => LocationPermission.deniedForever);
    await tester.runAsync(() => controller.check());
    for (final showAvailable in [false, true]) {
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(body: CoverageBanner(showAvailable: showAvailable)),
        ),
      );
      expect(find.text(CoverageStatus.deniedForever.message), findsOneWidget);
      expect(find.text('إعادة المحاولة'), findsOneWidget);
      expect(find.text('إعدادات الموقع'), findsNothing);
    }
    debugDefaultTargetPlatformOverride = null;
  });
}
