import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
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
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/storage/token_storage.dart';
import 'package:tawseel/core/widgets/coverage_banner.dart';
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
  Stream<Position> positions() => stream.stream;
  @override
  Future<bool> isEnabled() async => true;
  @override
  Future<LocationPermission> permission() async =>
      LocationPermission.whileInUse;
}

class _Location extends Mock implements ForegroundLocation {}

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
    when(() => location.current()).thenAnswer((_) async => _fix());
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
    controller.dispose();
    storage.dispose();
    api.dispose();
    api.dio.close(force: true);
    await getIt.reset();
    debugDefaultTargetPlatformOverride = null;
    HttpOverrides.global = previousOverrides;
    PackageInfoPlatform.instance = previousPackageReader;
    dotenv.clean();
    updateRequiredNotifier.value = false;
    maintenanceNotifier.markUp();
  });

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
    'customer role persistence triggers login/registration check; captains are exempt',
    () async {
      await storage.setUserRole('driver');
      controller.start();
      await Future<void>.delayed(Duration.zero);
      expect(server.requests, isEmpty);
      server.disabled = true;
      await storage.setUserRole('customer');
      expect((await controller.check()).status, CoverageStatus.disabled);
      expect(server.requests, hasLength(1));
      await storage.setUserRole('driver');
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
    'submit waits for login check, then obtains its OWN fresh fix',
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
          expect(CoverageStatus.outside.message, contains('نعتذر'));
          expect(
            CoverageStatus.outside.message,
            contains('لا يمكننا خدمتك في موقعك الحالي'),
          );
          expect(CoverageStatus.outside.message, contains('قريباً'));
          expect(
            CoverageStatus.outside.message,
            contains('التصفح ومتابعة طلباتك الحالية'),
          );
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
      await expectLater(
        orders.createOrder({'orderType': 'SHIPPING'}),
        throwsA(isA<CoverageBlocked>()),
      );
      expect(
        controller.status,
        permission == LocationPermission.denied
            ? CoverageStatus.denied
            : CoverageStatus.deniedForever,
      );
      expect(server.orders, isEmpty);
      verifyNever(() => location.current());
    });
  }

  test(
    'location off, poor accuracy, stale/future fixes and timeout are not outside coverage',
    () async {
      when(() => location.isEnabled()).thenAnswer((_) async => false);
      expect((await controller.check()).status, CoverageStatus.locationOff);
      when(() => location.isEnabled()).thenAnswer((_) async => true);
      when(
        () => location.current(),
      ).thenAnswer((_) async => _fix(accuracy: 101));
      expect((await controller.check()).status, CoverageStatus.uncertain);
      for (final time in [
        DateTime.now().subtract(const Duration(minutes: 3)),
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
    'settings failures are explicit and do not schedule a return check',
    () async {
      when(
        () => location.permission(),
      ).thenAnswer((_) async => LocationPermission.deniedForever);
      await controller.check();
      when(
        () => location.openAppSettings(),
      ).thenThrow(StateError('native settings unavailable'));
      expect(await controller.openSettings(), isFalse);
      controller.setForeground(false);
      controller.setForeground(true);
      expect(server.requests, hasLength(1));
    },
  );

  test(
    'native acquisition cancels its stream after a fix and after an error',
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
          native.stream.add(_fix());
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
    'iOS global location-off shows manual settings path, not a misleading switch button',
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
      expect(find.text('إعادة التحقق'), findsOneWidget);
      expect(await controller.openSettings(), isFalse);
      verifyNever(() => location.openLocationSettings());
      verifyNever(() => location.openAppSettings());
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
    'nonblocking RTL banner offers retry/settings alongside browsing',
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
      expect(find.text('إعادة التحقق'), findsOneWidget);
      expect(find.text('إعدادات الموقع'), findsOneWidget);
      await tester.tap(find.text('طلباتي'));
      expect(browsed, isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
