import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:package_info_plus_platform_interface/package_info_data.dart';
import 'package:package_info_plus_platform_interface/package_info_platform_interface.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/api_client.dart';
import 'package:tawseel/core/network/maintenance_notifier.dart';
import 'package:tawseel/core/network/update_required_notifier.dart';
import 'package:tawseel/core/services/session_lifecycle_hooks.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/services/user_profile_service.dart';
import 'package:tawseel/core/storage/token_storage.dart';
import 'package:tawseel/features/auth/domain/usecases/delete_account_usecase.dart';
import 'package:tawseel/features/customer_profile/presentation/cubit/profile_cubit.dart';
import 'package:tawseel/features/customer_profile/presentation/cubit/profile_state.dart';
import 'package:tawseel/features/driver_home/data/active_order_store.dart';
import 'package:tawseel/features/driver_home/presentation/cubit/driver_session_cubit.dart';
import 'package:tawseel/features/driver_profile/presentation/cubit/driver_profile_cubit.dart';

class _DriverSession extends Fake implements DriverSessionCubit {
  int resets = 0;

  @override
  void reset() => resets++;
}

class _DeleteAccount extends Mock implements DeleteAccountUseCase {}

class _SecureStorage extends Mock implements FlutterSecureStorage {}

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
  int attempts = 0;

  @override
  HttpClient createHttpClient(SecurityContext? context) {
    attempts++;
    throw StateError('Logout tests must not open network connections');
  }
}

class _Adapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  final cancelled = <RequestOptions>[];
  final called = Completer<void>();
  FutureOr<ResponseBody> Function(RequestOptions) respond = (_) =>
      throw StateError('Unscripted transport request');

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    // Dio mutates the original options on retry; retain the first Bearer too.
    final snapshot = options.copyWith(
      headers: Map.of(options.headers),
      extra: Map.of(options.extra),
    );
    requests.add(snapshot);
    cancelFuture?.then((_) => cancelled.add(snapshot));
    if (!called.isCompleted) called.complete();
    // Deliberately allow a response after cancellation to exercise stale work.
    return await respond(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody _reply(int status, [Object? body = const {'success': true}]) =>
    ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

const _refreshed = {
  'success': true,
  'data': {
    'accessToken': 'refreshed-access',
    'refreshToken': 'refreshed-refresh',
  },
};
const _completionLimit = Duration(seconds: 2);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late SharedPreferences prefs;
  late StorageService storage;
  late TokenStorage tokens;
  late ActiveOrderStore activeOrders;
  late _DriverSession driver;
  late _Adapter mainAdapter;
  late _Adapter sessionAdapter;
  late ApiClient client;
  late _NoNetwork noNetwork;
  HttpOverrides? previousHttpOverrides;
  late PackageInfoPlatform previousPackageReader;

  Future<void> seedSession({int userId = 1}) async {
    await storage.saveUserProfile(
      userId: userId,
      fullName: 'Fixture $userId',
      phoneNumber: 'fixture-phone',
      address: 'Fixture address',
    );
    await storage.setUserRole('customer');
    await tokens.saveTokens(
      accessToken: 'access-$userId',
      refreshToken: 'refresh-$userId',
    );
    await storage.saveCartRecipientInfo(
      name: 'Fixture recipient',
      phone: 'fixture-phone',
      address: 'Fixture destination',
      notes: 'Fixture note',
    );
    await prefs.setString('captain_active_order', '{"id":$userId}');
    await prefs.setString('captain_completed_orders', '[]');
    await activeOrders.saveIsAvailable(true);
  }

  void createClient() {
    client = ApiClient(tokens, storage);
    client.dio.httpClientAdapter = mainAdapter;
    client.sessionDio.httpClientAdapter = sessionAdapter;
    addTearDown(() {
      client.dispose();
      client.dio.close(force: true);
    });
  }

  Future<void> expectLoggedOut({int resets = 1}) async {
    expect(await tokens.getToken(), isNull);
    expect(await tokens.getRefreshToken(), isNull);
    expect(prefs.getKeys(), {'is_onboarding_completed'});
    expect(storage.isOnboardingCompleted(), isTrue);
    expect(storage.isLoggingOut, isFalse);
    expect(driver.resets, resets);
  }

  setUp(() async {
    previousPackageReader = PackageInfoPlatform.instance;
    PackageInfoPlatform.instance = _PackageReader();
    previousHttpOverrides = HttpOverrides.current;
    noNetwork = _NoNetwork();
    HttpOverrides.global = noNetwork;
    // In-memory config and manual DI only; no Firebase or real screens.
    dotenv.testLoad(
      fileInput:
          'API_BASE_URL=https://example.invalid/api/v1\nAPP_TOKEN=test-build',
    );
    updateRequiredNotifier.value = false;
    maintenanceNotifier.markUp();
    maintenanceNotifier.returnLocation = null;
    SharedPreferences.setMockInitialValues({'is_onboarding_completed': true});
    FlutterSecureStorage.setMockInitialValues({});
    prefs = await SharedPreferences.getInstance();
    storage = StorageService(prefs);
    tokens = TokenStorage(const FlutterSecureStorage());
    activeOrders = ActiveOrderStore(prefs);
    driver = _DriverSession();
    mainAdapter = _Adapter();
    sessionAdapter = _Adapter();
    getIt.registerSingleton<StorageService>(storage);
    getIt.registerSingleton<DriverSessionCubit>(driver);
    getIt.registerSingleton<ActiveOrderStore>(activeOrders);
    getIt.registerSingleton<SessionLifecycleHooks>(
      SessionLifecycleHooks(
        onResetDriverSession: driver.reset,
        onClearActiveOrderStore: activeOrders.clear,
      ),
    );
    await seedSession();
  });

  tearDown(() async {
    PackageInfoPlatform.instance = previousPackageReader;
    await getIt.reset();
    updateRequiredNotifier.value = false;
    maintenanceNotifier.markUp();
    maintenanceNotifier.returnLocation = null;
    dotenv.clean();
    HttpOverrides.global = previousHttpOverrides;
    expect(noNetwork.attempts, 0);
    expect(
      [...mainAdapter.requests, ...sessionAdapter.requests].where(
        (request) =>
            request.path == '/auth/refresh-fcmtoken' ||
            request.path == '/captain/status',
      ),
      isEmpty,
      reason: 'Logout must not send empty FCM tokens or captain status updates',
    );
  });

  testWidgets('idle session does not refresh tokens periodically', (
    tester,
  ) async {
    tokens = TokenStorage(const FlutterSecureStorage());
    createClient();
    sessionAdapter.respond = (_) => _reply(200, _refreshed);

    try {
      for (var tick = 0; tick < 4; tick++) {
        await tester.pump(const Duration(seconds: 30));
        await tester.pump();
      }

      expect(mainAdapter.requests, isEmpty);
      expect(sessionAdapter.requests, isEmpty);
      expect(await tokens.getToken(), 'access-1');
      expect(storage.getUserRole(), 'customer');
      expect(driver.resets, 0);
    } finally {
      client.dispose();
      client.dio.close(force: true);
    }
  });

  for (final errorCode in ['ACCOUNT_DISABLED', 'FORBIDDEN']) {
    test('protected 403 $errorCode only logs out disabled accounts', () async {
      createClient();
      mainAdapter.respond = (_) =>
          _reply(403, {'error': errorCode, 'message': 'Permission denied'});

      await expectLater(
        client.dio.get<dynamic>('/client/pricing').timeout(_completionLimit),
        throwsA(isA<DioException>()),
      );
      await Future<void>.delayed(Duration.zero);

      expect(mainAdapter.requests, hasLength(1));
      expect(sessionAdapter.requests, isEmpty);
      expect(updateRequiredNotifier.value, isFalse);
      expect(maintenanceNotifier.isDown, isFalse);
      if (errorCode == 'ACCOUNT_DISABLED') {
        await expectLoggedOut();
      } else {
        expect(await tokens.getToken(), 'access-1');
        expect(await tokens.getRefreshToken(), 'refresh-1');
        expect(storage.getUserRole(), 'customer');
        expect(driver.resets, 0);
      }
    });
  }

  for (final isCaptain in [false, true]) {
    test(
      '${isCaptain ? 'captain' : 'customer'} profile only POSTs auth/logout',
      () async {
        createClient();
        if (isCaptain) await storage.setUserRole('driver');
        final generation = storage.sessionGeneration;
        final delete = _DeleteAccount();
        final profileService = UserProfileService(client, storage);
        final customer = ProfileCubit(storage, client, delete, profileService);
        final captain = DriverProfileCubit(storage, client, profileService);
        addTearDown(customer.close);
        addTearDown(captain.close);
        sessionAdapter.respond = (_) => _reply(200);

        await (isCaptain ? captain.logout() : customer.logout()).timeout(
          _completionLimit,
        );

        expect(mainAdapter.requests, isEmpty);
        final request = sessionAdapter.requests.single;
        expect(request.method, 'POST');
        expect(request.path, '/auth/logout');
        expect(request.data, isNull);
        expect(request.queryParameters, isEmpty);
        expect(request.headers['Authorization'], 'Bearer access-1');
        expect(request.headers['x-app-token'], 'test-build');
        expect(request.headers['x-app-kind'], 'mobile');
        expect(request.headers['x-app-platform'], 'android');
        expect(request.headers['x-app-version'], '2.3.4');
        expect(request.headers['x-app-build'], '87');
        expect(
          isCaptain ? captain.state : customer.state,
          isA<ProfileInitial>(),
        );
        expect(storage.isCurrentSession(generation), isFalse);
        verifyNever(() => delete.call());
        await expectLoggedOut();
      },
    );
  }

  test(
    'server errors, offline logout and local-only cleanup all finish',
    () async {
      createClient();
      for (var attempt = 0; attempt < 3; attempt++) {
        if (attempt != 0) await seedSession(userId: attempt + 1);
        sessionAdapter.respond = (options) {
          if (attempt == 0) return _reply(500);
          throw DioException(
            requestOptions: options,
            type: DioExceptionType.connectionError,
            error: const SocketException('Offline fixture'),
          );
        };
        await client
            .logout(notifyServer: attempt != 2)
            .timeout(_completionLimit);
        await expectLoggedOut(resets: attempt + 1);
      }
      expect(mainAdapter.requests, isEmpty);
      expect(
        sessionAdapter.requests.map(
          (request) => '${request.method} ${request.path}',
        ),
        ['POST /auth/logout', 'POST /auth/logout'],
      );
      expect(updateRequiredNotifier.value, isFalse);
    },
  );

  testWidgets(
    'one 3-second deadline cancels logout refresh and ignores its late reply',
    (tester) async {
      // The seeded platform mock is shared, but the serialized-write Future
      // must be created in this fake zone rather than setUp's real zone.
      tokens = TokenStorage(const FlutterSecureStorage());
      createClient();
      final logoutReply = Completer<ResponseBody>();
      final refreshReply = Completer<ResponseBody>();
      sessionAdapter.respond = (options) => options.path == '/auth/logout'
          ? logoutReply.future
          : refreshReply.future;
      Future<void> flush() async {
        for (var turn = 0; turn < 4; turn++) {
          await tester.pump(Duration.zero);
        }
      }

      try {
        expect(ApiClient.logoutTimeout, const Duration(seconds: 3));
        var finished = false;
        final logout = client.logout().whenComplete(() => finished = true);
        final completed = expectLater(logout, completes);
        await flush();
        expect(sessionAdapter.requests.single.path, '/auth/logout');
        expect(storage.isLoggingOut, isTrue);

        await tester.pump(const Duration(seconds: 2));
        logoutReply.complete(_reply(401));
        await flush();
        expect(sessionAdapter.requests.map((request) => request.path), [
          '/auth/logout',
          '/auth/refresh-token',
        ]);
        await tester.pump(const Duration(milliseconds: 999));
        expect(finished, isFalse);
        await tester.pump(const Duration(milliseconds: 1));
        await flush();
        expect(
          finished,
          isTrue,
          reason: 'The refresh must share the logout deadline',
        );
        await completed;
        expect(sessionAdapter.requests.last.cancelToken!.isCancelled, isTrue);
        expect(
          sessionAdapter.cancelled,
          contains(sessionAdapter.requests.last),
        );
        await expectLoggedOut();

        refreshReply.complete(_reply(200, _refreshed));
        await flush();
        await expectLoggedOut();
        expect(sessionAdapter.requests, hasLength(2));
        expect(mainAdapter.requests, isEmpty);
      } finally {
        if (!logoutReply.isCompleted) logoutReply.complete(_reply(500));
        if (!refreshReply.isCompleted) refreshReply.complete(_reply(500));
        client.dispose();
        client.dio.close(force: true);
        await flush();
      }
    },
    timeout: const Timeout(Duration(seconds: 20)),
  );

  for (final hasRefreshToken in [false, true]) {
    test(
      '${hasRefreshToken ? 'failed' : 'missing'} refresh forces local logout without deadlock',
      () async {
        if (!hasRefreshToken) {
          await tokens.clearToken();
          await tokens.saveToken('access-1');
        }
        createClient();
        mainAdapter.respond = (_) => _reply(401);
        sessionAdapter.respond = (_) =>
            _reply(403, {'error': 'ACCOUNT_DISABLED'});

        await expectLater(
          client.dio.get<dynamic>('/client/pricing').timeout(_completionLimit),
          throwsA(isA<DioException>()),
        );
        // Cancellation can reach the caller before local cleanup's microtasks.
        await Future<void>.delayed(Duration.zero);

        expect(mainAdapter.requests, hasLength(1));
        expect(
          sessionAdapter.requests.map(
            (request) => '${request.method} ${request.path}',
          ),
          hasRefreshToken ? ['POST /auth/refresh-token'] : isEmpty,
        );
        expect(updateRequiredNotifier.value, isFalse);
        await expectLoggedOut();
      },
    );
  }

  for (final retryStatus in [400, 401]) {
    test(
      'refresh followed by retry $retryStatus settles after exactly one retry',
      () async {
        createClient();
        mainAdapter.respond = (_) =>
            _reply(mainAdapter.requests.length == 1 ? 401 : retryStatus);
        sessionAdapter.respond = (_) => _reply(200, _refreshed);

        await expectLater(
          client.dio.get<dynamic>('/client/pricing').timeout(_completionLimit),
          throwsA(
            retryStatus == 400
                ? isA<DioException>().having(
                    (error) => error.response?.statusCode,
                    'status',
                    400,
                  )
                : isA<DioException>(),
          ),
        );

        expect(mainAdapter.requests, hasLength(2));
        expect(
          mainAdapter.requests.map(
            (request) => request.headers['Authorization'],
          ),
          ['Bearer access-1', 'Bearer refreshed-access'],
        );
        expect(sessionAdapter.requests.single.path, '/auth/refresh-token');
        expect(sessionAdapter.requests.single.data, {
          'refreshToken': 'refresh-1',
        });
        if (retryStatus == 401) {
          await Future<void>.delayed(Duration.zero);
          await expectLoggedOut();
        } else {
          expect(await tokens.getToken(), 'refreshed-access');
          expect(await tokens.getRefreshToken(), 'refreshed-refresh');
          expect(storage.getUserId(), 1);
          expect(driver.resets, 0);
        }
      },
    );
  }

  test('expired access refreshes only to complete server logout', () async {
    createClient();
    sessionAdapter.respond = (options) async {
      if (options.path == '/auth/refresh-token') {
        return _reply(200, _refreshed);
      }
      if (options.headers['Authorization'] == 'Bearer access-1') {
        return _reply(401);
      }
      expect(options.headers['Authorization'], 'Bearer refreshed-access');
      expect(await tokens.getToken(), 'access-1');
      expect(await tokens.getRefreshToken(), 'refresh-1');
      return _reply(200);
    };

    await client.logout().timeout(_completionLimit);

    expect(mainAdapter.requests, isEmpty);
    expect(sessionAdapter.requests.map((request) => request.path), [
      '/auth/logout',
      '/auth/refresh-token',
      '/auth/logout',
    ]);
    await expectLoggedOut();
  });

  test('overlapping logout calls share the same cleanup', () async {
    createClient();
    final response = Completer<ResponseBody>();
    sessionAdapter.respond = (_) => response.future;
    final first = client.logout();
    final second = client.logout();
    expect(second, same(first));
    await sessionAdapter.called.future.timeout(_completionLimit);
    expect(driver.resets, 1);
    response.complete(_reply(200));
    await Future.wait([first, second]).timeout(_completionLimit);
    expect(sessionAdapter.requests, hasLength(1));
    await expectLoggedOut();
  });

  test(
    'concurrent 401s share a single refresh and both retry successfully',
    () async {
      createClient();
      final refresh = Completer<ResponseBody>();
      mainAdapter.respond = (options) => _reply(
        options.headers['Authorization'] == 'Bearer access-1' ? 401 : 200,
      );
      sessionAdapter.respond = (_) => refresh.future;
      final requests = Future.wait([
        client.dio.get<dynamic>('/client/pricing'),
        client.dio.get<dynamic>('/client/ads'),
      ]);
      await sessionAdapter.called.future.timeout(_completionLimit);
      await Future<void>.delayed(Duration.zero);
      expect(mainAdapter.requests, hasLength(2));
      expect(sessionAdapter.requests, hasLength(1));
      refresh.complete(_reply(200, _refreshed));

      final responses = await requests.timeout(_completionLimit);
      expect(responses.map((response) => response.statusCode), [200, 200]);
      expect(mainAdapter.requests, hasLength(4));
      expect(sessionAdapter.requests.single.path, '/auth/refresh-token');
      expect(await tokens.getToken(), 'refreshed-access');
      expect(await tokens.getRefreshToken(), 'refreshed-refresh');
      expect(driver.resets, 0);
    },
  );

  for (final lateStatus in [200, 403]) {
    test(
      'late refresh $lateStatus cannot overwrite or log out a new session',
      () async {
        createClient();
        final refresh = Completer<ResponseBody>();
        mainAdapter.respond = (_) => _reply(401);
        sessionAdapter.respond = (_) => refresh.future;
        final request = expectLater(
          client.dio.get<dynamic>('/client/pricing').timeout(_completionLimit),
          throwsA(isA<DioException>()),
        );
        await sessionAdapter.called.future.timeout(_completionLimit);
        await client.logout(notifyServer: false).timeout(_completionLimit);
        await expectLoggedOut();
        await seedSession(userId: 2);
        final generation = storage.sessionGeneration;

        refresh.complete(
          _reply(
            lateStatus,
            lateStatus == 200 ? _refreshed : {'error': 'ACCOUNT_DISABLED'},
          ),
        );
        await request;
        await Future<void>.delayed(Duration.zero);

        expect(await tokens.getToken(), 'access-2');
        expect(await tokens.getRefreshToken(), 'refresh-2');
        expect(storage.getUserId(), 2);
        expect(storage.getFullName(), 'Fixture 2');
        expect(storage.getUserRole(), 'customer');
        expect(storage.isCurrentSession(generation), isTrue);
        expect(activeOrders.readIsAvailable(), isTrue);
        expect(driver.resets, 1);
        expect(mainAdapter.requests, hasLength(1));
        expect(sessionAdapter.requests.single.path, '/auth/refresh-token');
        expect(
          sessionAdapter.cancelled,
          contains(sessionAdapter.requests.single),
        );
      },
    );
  }

  test(
    'logout deletes tokens after an already-started secure save finishes',
    () async {
      final secure = _SecureStorage();
      final values = {'auth_token': 'access-1', 'refresh_token': 'refresh-1'};
      final events = <String>[];
      final writing = Completer<void>();
      final release = Completer<void>();
      when(
        () => secure.read(key: any(named: 'key')),
      ).thenAnswer((call) async => values[call.namedArguments[#key]]);
      when(
        () => secure.write(
          key: any(named: 'key'),
          value: any(named: 'value'),
        ),
      ).thenAnswer((call) async {
        final key = call.namedArguments[#key] as String;
        if (key == 'auth_token') {
          writing.complete();
          await release.future;
        }
        events.add('write:$key');
        values[key] = call.namedArguments[#value] as String;
      });
      when(() => secure.delete(key: any(named: 'key'))).thenAnswer((
        call,
      ) async {
        final key = call.namedArguments[#key] as String;
        events.add('delete:$key');
        values.remove(key);
      });
      tokens = TokenStorage(secure);
      createClient();
      addTearDown(() {
        if (!release.isCompleted) release.complete();
      });
      mainAdapter.respond = (_) => _reply(401);
      sessionAdapter.respond = (_) => _reply(200, _refreshed);
      final request = expectLater(
        client.dio.get<dynamic>('/client/pricing').timeout(_completionLimit),
        throwsA(isA<DioException>()),
      );
      await writing.future.timeout(_completionLimit);
      var finished = false;
      final logout = client
          .logout(notifyServer: false)
          .then((_) => finished = true);
      await Future<void>.delayed(Duration.zero);
      expect(storage.isLoggingOut, isTrue);
      expect(finished, isFalse);
      expect(
        events,
        isEmpty,
        reason: 'Deletion must wait for the pending save',
      );

      release.complete();
      await logout.timeout(_completionLimit);
      await request;
      expect(events, [
        'write:auth_token',
        'write:refresh_token',
        'delete:auth_token',
        'delete:refresh_token',
      ]);
      expect(values, isEmpty);
      await expectLoggedOut();
    },
  );

  test(
    'private logout transport gates only the exact app-token rejection',
    () async {
      createClient();
      var resets = 0;
      for (final message in ['Permission denied', 'Invalid Token']) {
        if (resets != 0) await seedSession(userId: 2);
        sessionAdapter.respond = (_) => _reply(403, {
          'success': false,
          'error': 'FORBIDDEN',
          'message': message,
        });
        await client.logout().timeout(_completionLimit);
        expect(updateRequiredNotifier.value, message == 'Invalid Token');
        await expectLoggedOut(resets: ++resets);
      }
      expect(mainAdapter.requests, isEmpty);
      expect(sessionAdapter.requests.map((request) => request.path), [
        '/auth/logout',
        '/auth/logout',
      ]);
    },
  );
}
