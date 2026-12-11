import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:injectable/injectable.dart';

import '../../features/driver_home/data/active_order_store.dart';
import '../../features/driver_home/presentation/cubit/driver_session_cubit.dart';
import '../di/injection.dart';
import '../router/app_router.dart';
import '../services/storage_service.dart';
import '../storage/token_storage.dart';
import '../widgets/app_snackbar.dart';
import 'api_endpoints.dart';
import 'installed_app_headers.dart';
import 'maintenance_notifier.dart';
import 'update_required_notifier.dart';

typedef _RefreshResult = ({String? token, DioException? error});

@lazySingleton
class ApiClient {
  final Dio dio;
  final TokenStorage _tokenStorage;
  final StorageService _storageService;
  late final Dio _refreshDio;
  bool _forcingDisabledLogout = false;
  bool _checkingCompatibility = false;
  CancelToken _sessionRequests = CancelToken();
  Future<void>? _logoutFuture;
  Future<_RefreshResult>? _refreshFuture;
  int? _refreshGeneration;

  static const sessionGenerationKey = 'tawseel.sessionGeneration';
  static const _retriedKey = 'tawseel.authRetried';
  static const logoutTimeout = Duration(seconds: 3);

  @visibleForTesting
  Dio get sessionDio => _refreshDio;

  String? get userRole => _storageService.getUserRole();

  ApiClient(TokenStorage tokenStorage, StorageService storageService)
    : _tokenStorage = tokenStorage,
      _storageService = storageService,
      dio = Dio(
        BaseOptions(
          baseUrl: ApiConfig.baseUrl,
          headers: {'Content-Type': 'application/json', 'x-app-token': dotenv.env['APP_TOKEN'] ?? ''},
          // Without these, a request with no clean response (a slow
          // backend, a dropped connection the OS never reports) can hang
          // forever — the caller's `await` never resolves, so e.g. the
          // login button's spinner never stops. Every call now fails
          // through to a normal DioException instead.
          connectTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 30),
          sendTimeout: const Duration(seconds: 30),
        ),
      ) {
    _refreshDio = Dio(
      BaseOptions(
        baseUrl: ApiConfig.baseUrl,
        headers: {'Content-Type': 'application/json', 'x-app-token': dotenv.env['APP_TOKEN'] ?? ''},
        connectTimeout: const Duration(seconds: 30),
        receiveTimeout: const Duration(seconds: 30),
        sendTimeout: const Duration(seconds: 30),
      ),
    );
    final installedAppHeaders = InstalledAppHeaders();
    _refreshDio.interceptors.add(installedAppHeaders);
    dio.interceptors.add(
      // Error recovery retries through Dio, so its handlers must be reentrant.
      InterceptorsWrapper(
        onRequest: (options, handler) async {
          if (_isPublicAuthPath(options.path)) {
            try {
              await installedAppHeaders.inject(options);
              return handler.next(options);
            } on DioException catch (error) {
              return handler.reject(error);
            }
          }
          final generation =
              options.extra.putIfAbsent(sessionGenerationKey, () => _storageService.sessionGeneration) as int;
          options.cancelToken ??= _sessionRequests;
          try {
            await installedAppHeaders.inject(options);
            if (!_storageService.isCurrentSession(generation)) {
              return handler.reject(_sessionEnded(options));
            }
            final token = await _tokenStorage.getToken();
            if (!_storageService.isCurrentSession(generation)) {
              return handler.reject(_sessionEnded(options));
            }
            if (token != null) {
              options.headers['Authorization'] = 'Bearer $token';
            } else {
              options.headers.remove('Authorization');
            }
            handler.next(options);
          } catch (error, stackTrace) {
            handler.reject(error is DioException
                ? error
                : DioException(requestOptions: options, error: error, stackTrace: stackTrace));
          }
        },
        onResponse: (response, handler) {
          final generation = response.requestOptions.extra[sessionGenerationKey] as int?;
          if (generation != null && !_storageService.isCurrentSession(generation)) {
            return handler.reject(_sessionEnded(response.requestOptions));
          }
          handler.next(response);
        },
        onError: (DioException e, handler) async {
          if (_handleServerGate(e)) {
            return handler.next(e);
          }

          final generation = e.requestOptions.extra[sessionGenerationKey] as int?;
          if (_isPublicAuthPath(e.requestOptions.path) ||
              e.type == DioExceptionType.cancel ||
              generation == null ||
              !_storageService.isCurrentSession(generation)) {
            return handler.next(e);
          }

          final data = e.response?.data;
          if (e.response?.statusCode == 403 && data is Map && data['error'] == 'ACCOUNT_DISABLED') {
            await _forceLogoutDisabledAccount();
            return handler.next(e);
          }

          if (e.response?.statusCode == 401) {
            if (e.requestOptions.extra[_retriedKey] != true) {
              final refreshed = await _tryRefreshToken();
              if (!_storageService.isCurrentSession(generation)) {
                return handler.next(e);
              }
              if (refreshed.error != null) {
                return handler.next(refreshed.error!.copyWith(requestOptions: e.requestOptions));
              }
              final newAccessToken = refreshed.token;
              if (newAccessToken != null) {
                e.requestOptions.extra[_retriedKey] = true;
                e.requestOptions.headers['Authorization'] = 'Bearer $newAccessToken';
                if (e.requestOptions.data is FormData) {
                  e.requestOptions.data = (e.requestOptions.data as FormData).clone();
                }
                try {
                  final retryResponse = await dio.fetch(e.requestOptions);
                  return handler.resolve(retryResponse);
                } on DioException catch (retryError) {
                  return handler.next(retryError);
                }
              }
            }
            await _forceLogoutDisabledAccount(showDisabledMessage: false);
          }
          return handler.next(e);
        },
      ),
    );
  }

  void dispose() {
    _sessionRequests.cancel('API client disposed');
    _refreshDio.close(force: true);
  }

  bool _isPublicAuthPath(String path) =>
      path == ApiEndpoints.requestOtp ||
      path == ApiEndpoints.verifyOtp ||
      path == ApiEndpoints.completeRegistration ||
      path == ApiEndpoints.appCheck ||
      path == ApiEndpoints.refreshToken;

  DioException _sessionEnded(RequestOptions options) =>
      DioException(requestOptions: options, type: DioExceptionType.cancel, error: 'Session ended');

  bool _handleServerGate(DioException error) {
    if (isAppTokenRejected(error.response?.statusCode, error.response?.data)) {
      updateRequiredNotifier.value = true;
      return true;
    }
    if (error.response?.statusCode == 503 &&
        error.response?.data is Map &&
        error.response?.data['error'] == 'SERVICE_UNAVAILABLE') {
      maintenanceNotifier.markDown();
      return true;
    }
    return false;
  }

  Future<void> logout({bool notifyServer = true}) => _logoutFuture ??= _endSession(notifyServer).whenComplete(() {
    _logoutFuture = null;
  });

  Future<void> _endSession(bool notifyServer) async {
    _storageService.beginLogout();
    _sessionRequests.cancel('Session ended');
    final cancellation = CancelToken();
    try {
      getIt<DriverSessionCubit>().reset();
      if (notifyServer) {
        try {
          await _notifyServerLogout(
            cancellation,
          ).timeout(logoutTimeout, onTimeout: () => cancellation.cancel('Logout deadline exceeded'));
        } on DioException catch (error) {
          _handleServerGate(error);
        } catch (_) {
          // Server cleanup is best-effort; local logout must still finish.
        }
      }
    } finally {
      cancellation.cancel('Logout finished');
      try {
        await Future.wait<void>([
          _tokenStorage.clearToken(),
          _storageService.clearSession().then<void>((_) {}),
          Future<void>.sync(() => getIt<ActiveOrderStore>().clear()),
        ]);
      } finally {
        _sessionRequests = CancelToken();
        _storageService.endLogout();
      }
    }
  }

  Future<void> _notifyServerLogout(CancelToken cancellation) async {
    final tokens = await Future.wait([_tokenStorage.getToken(), _tokenStorage.getRefreshToken()]);
    if (cancellation.isCancelled) return;
    final accessToken = tokens[0];
    final refreshToken = tokens[1];

    Future<void> send(String token) async {
      await _refreshDio.post<void>(
        ApiEndpoints.logout,
        options: Options(headers: {'Authorization': 'Bearer $token'}),
        cancelToken: cancellation,
      );
    }

    if (accessToken != null) {
      try {
        await send(accessToken);
        return;
      } on DioException catch (error) {
        if (error.response?.statusCode != 401) rethrow;
      }
    }
    if (refreshToken == null || cancellation.isCancelled) return;
    // Any refresh here belongs only to the ending session; never persist it.
    final response = await _refreshDio.post(
      ApiEndpoints.refreshToken,
      data: {'refreshToken': refreshToken},
      cancelToken: cancellation,
    );
    if (cancellation.isCancelled) return;
    final data = response.data['data'];
    final token = data['accessToken'] ?? data['accesstoken'];
    if (token is String && token.isNotEmpty) await send(token);
  }

  /// Clears the local session after server rejection; the API enforces access.
  Future<void> _forceLogoutDisabledAccount({bool showDisabledMessage = true}) async {
    if (_forcingDisabledLogout || _storageService.isLoggingOut) return;
    _forcingDisabledLogout = true;
    try {
      await logout(notifyServer: false);
      appRouter.go('/login');
      if (showDisabledMessage) {
        final context = appRouter.routerDelegate.navigatorKey.currentContext;
        if (context != null && context.mounted) {
          AppSnackbar.error(context, 'تم تعطيل حسابك من قبل الإدارة. تواصل مع الدعم الفني لتفعيله.');
        }
      }
    } catch (_) {
      // This cleanup must never surface as an unhandled exception out of a
      // Dio interceptor — a failure here (e.g. a cubit not yet resolvable)
      // shouldn't crash whatever request triggered it.
      if (kDebugMode) debugPrint('[force-logout] local cleanup failed');
    } finally {
      _forcingDisabledLogout = false;
    }
  }

  /// Also runs without a session, so opening login detects an obsolete build.
  Future<void> checkAppCompatibility() async {
    if (_checkingCompatibility || updateRequiredNotifier.value) return;
    _checkingCompatibility = true;
    try {
      await dio.get<void>(ApiEndpoints.appCheck);
    } on DioException {
      // The interceptor handles rejection. Offline is not proof of an old build.
    } finally {
      _checkingCompatibility = false;
    }
  }

  /// Rotates the token pair when the app opens or resumes.
  ///
  /// The 401 interceptor already recovers an expired access token, but the
  /// refresh token only rolls when such a recovery happens. Without this,
  /// a customer who does not trigger an authenticated 401 for the refresh
  /// lifetime is logged out on their next visit. Network failures, gates and
  /// malformed responses keep the local session; only a definitive auth
  /// rejection (expired/missing refresh token) ends it, matching the
  /// interceptor path.
  Future<void> ensureFreshSession() async {
    if (_storageService.isLoggingOut ||
        _storageService.getUserRole() == null) {
      return;
    }
    final result = await _tryRefreshToken();
    if (result.error != null || result.token != null) return;
    await _forceLogoutDisabledAccount(showDisabledMessage: false);
  }

  /// Cancels all in-flight session-scoped requests and rotates the token so
  /// subsequent requests (e.g. after a role switch) use a fresh cancel scope.
  void cancelSessionRequests([String reason = 'Session changed']) {
    _sessionRequests.cancel(reason);
    _sessionRequests = CancelToken();
  }

  /// True when the API confirms maintenance mode is off.
  ///
  /// Uses the public (app-token gated) `GET /auth/maintenance-status` probe.
  /// If an older server responds with `404`, falls back to probing a protected
  /// route behind `checkMaintenance` with the current access token so recovery
  /// still works accurately without false positives from `/auth/refresh-token`.
  Future<bool> isBackendUp() async {
    try {
      final response = await _refreshDio.get(
        ApiEndpoints.maintenanceStatus,
        options: Options(validateStatus: (_) => true),
      );
      if (isAppTokenRejected(response.statusCode, response.data)) {
        updateRequiredNotifier.value = true;
        return false;
      }
      if (response.statusCode == 200 && response.data is Map) {
        final data = (response.data as Map)['data'];
        if (data is Map && data['maintenance'] is bool) {
          return !(data['maintenance'] as bool);
        }
      }
      if (response.statusCode == 503) {
        return false;
      }
      if (response.statusCode == 404) {
        // Backwards-compatible fallback for older servers before
        // `/auth/maintenance-status` is deployed.
        final token = await _tokenStorage.getToken();
        if (token == null || token.isEmpty) return false;
        final fallback = await _refreshDio.get(
          ApiEndpoints.clientBusyStatus,
          options: Options(
            headers: {'Authorization': 'Bearer $token'},
            validateStatus: (_) => true,
          ),
        );
        if (isAppTokenRejected(fallback.statusCode, fallback.data)) {
          updateRequiredNotifier.value = true;
          return false;
        }
        return fallback.statusCode != 503 && fallback.statusCode != 401;
      }
      return false;
    } catch (_) {
      // No connection / timeout — can't prove it's back, so treat as still down.
      return false;
    }
  }

  Future<_RefreshResult> _tryRefreshToken() {
    final generation = _storageService.sessionGeneration;
    if (!_storageService.isCurrentSession(generation)) {
      return Future.value((token: null, error: null));
    }
    if (_refreshFuture != null && _refreshGeneration == generation) {
      return _refreshFuture!;
    }
    _refreshGeneration = generation;
    late final Future<_RefreshResult> refresh;
    // Dio callbacks have distinct error zones. Share an explicit outcome, not a
    // failing future whose error cannot cross into another request's zone.
    refresh = _refreshForSession(generation, _sessionRequests).then<_RefreshResult>(
      (token) => (token: token, error: null),
      onError: (Object error, StackTrace stackTrace) => (
        token: null,
        error: error is DioException ? error : DioException(
          requestOptions: RequestOptions(path: ApiEndpoints.refreshToken),
          error: 'REFRESH_UNAVAILABLE', stackTrace: stackTrace,
        ),
      ),
    ).whenComplete(() {
      if (identical(_refreshFuture, refresh)) _refreshFuture = null;
    });
    _refreshFuture = refresh;
    return refresh;
  }

  Future<String?> _refreshForSession(int generation, CancelToken cancellation) async {
    try {
      final refreshToken = await _tokenStorage.getRefreshToken();
      if (refreshToken == null || !_storageService.isCurrentSession(generation)) {
        return null;
      }
      final response = await _refreshDio.post(
        ApiEndpoints.refreshToken,
        data: {'refreshToken': refreshToken},
        cancelToken: cancellation,
      );
      if (!_storageService.isCurrentSession(generation)) return null;
      final body = response.data;
      final data = body is Map ? body['data'] : null;
      final newAccessToken = data is Map ? data['accessToken'] ?? data['accesstoken'] : null;
      final newRefreshToken = data is Map ? data['refreshToken'] ?? data['refreshtoken'] : null;
      if (newAccessToken is! String || newAccessToken.isEmpty ||
          newRefreshToken is! String || newRefreshToken.isEmpty) {
        throw DioException(requestOptions: response.requestOptions, response: response,
            error: 'INVALID_REFRESH_RESPONSE');
      }
      await _tokenStorage.saveTokens(accessToken: newAccessToken, refreshToken: newRefreshToken);
      if (!_storageService.isCurrentSession(generation)) return null;
      if (kDebugMode) debugPrint('[session-check] refresh OK');
      return newAccessToken;
    } on DioException catch (e) {
      if (!_storageService.isCurrentSession(generation)) return null;
      final data = e.response?.data;
      final errorCode = data is Map && data['error'] is String ? data['error'] as String : null;
      if (kDebugMode) {
        debugPrint('[session-check] refresh failed: status=${e.response?.statusCode} error=$errorCode');
      }
      if (_handleServerGate(e)) rethrow;
      if (e.response?.statusCode == 403 && errorCode == 'ACCOUNT_DISABLED') {
        await _forceLogoutDisabledAccount();
        if (kDebugMode) debugPrint('[session-check] FORCED LOGOUT');
        return null;
      }
      // Only definitive auth rejection (or an absent refresh token above)
      // authorizes logout. Policy outages, gates and network failures do not.
      if (e.response?.statusCode == 401) return null;
      rethrow;
    } catch (_) {
      if (kDebugMode) {
        debugPrint('[session-check] refresh failed before completion');
      }
      throw DioException(
        requestOptions: RequestOptions(path: ApiEndpoints.refreshToken),
        error: 'REFRESH_UNAVAILABLE',
      );
    }
  }
}
