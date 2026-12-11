import 'dart:async';

import 'package:dio/dio.dart';

import '../../features/customer_history/data/orders_history_store.dart';
import '../../features/customer_shop/presentation/cubit/shop_cubit.dart';
import '../../features/driver_home/data/active_order_store.dart';
import '../../features/driver_home/presentation/cubit/driver_session_cubit.dart';
import '../di/injection.dart';
import '../models/store_summary.dart';
import '../network/api_client.dart';
import '../network/api_endpoints.dart';
import '../network/map_dio_error.dart';
import '../network/result.dart';
import '../router/app_router.dart';
import '../storage/token_storage.dart';
import 'fcm_service.dart';
import 'order_pressure_controller.dart';
import 'storage_service.dart';

/// Coordinates switching the active session role (`USER` <-> `CAPTAIN` or
/// `USER` <-> `STORE`) without logging out or leaking stale role state.
class RoleSwitchService {
  final ApiClient _apiClient;
  final TokenStorage _tokenStorage;
  final StorageService _storageService;

  bool _switching = false;
  bool get isSwitching => _switching;

  RoleSwitchService(
    this._apiClient,
    this._tokenStorage,
    this._storageService,
  );

  static String localRoleForApiRole(String apiRole) => switch (apiRole) {
    'CAPTAIN' => 'driver',
    'STORE' => 'store',
    _ => 'customer',
  };

  static String homeRouteForApiRole(String apiRole) => switch (apiRole) {
    'CAPTAIN' => '/driver/home',
    'STORE' => '/store/orders',
    _ => '/customer/home',
  };

  /// Calls `POST /auth/switch-role`, swaps tokens, bumps `sessionGeneration`,
  /// resets role-scoped state, updates persisted role metadata, and navigates
  /// to the destination shell (unless [navigate] is false).
  Future<Result<String>> switchRole(
    String targetApiRole, {
    bool navigate = true,
  }) async {
    if (_switching) {
      return const Failure('جارٍ تبديل الوضع بالفعل...');
    }
    _switching = true;
    try {
      final response = await _apiClient.dio.post(
        ApiEndpoints.switchRole,
        data: {'targetRole': targetApiRole},
      );
      final body = response.data;
      if (body is! Map<String, dynamic> || body['success'] != true) {
        final msg = body is Map ? body['message']?.toString() : null;
        return Failure(msg ?? 'تعذر تبديل الوضع، حاول مرة أخرى');
      }

      final data = body['data'] as Map<String, dynamic>;
      final accessToken = (data['accesstoken'] ?? data['accessToken']) as String?;
      final refreshToken = (data['refreshtoken'] ?? data['refreshToken']) as String?;
      final activeRole = (data['activeRole'] ?? targetApiRole).toString();
      if (accessToken == null || refreshToken == null) {
        return const Failure('استجابة غير صالحة من الخادم');
      }

      final rawRoles = data['availableRoles'];
      final availableRoles = rawRoles is List
          ? rawRoles.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
          : <String>[activeRole];
      final rawStore = data['store'];
      final storeSummary = rawStore is Map<String, dynamic>
          ? StoreSummary.fromJson(rawStore)
          : null;
      final userMap = data['user'] is Map<String, dynamic>
          ? data['user'] as Map<String, dynamic>
          : null;
      final primaryRole = userMap?['primaryRole']?.toString();

      // 1. Cancel & invalidate any in-flight role-scoped requests before swapping role.
      _apiClient.cancelSessionRequests('Role switched');
      _storageService.bumpSessionGeneration();

      // 2. Reset role-specific singletons when leaving a role.
      if (activeRole != 'CAPTAIN') {
        if (getIt.isRegistered<DriverSessionCubit>()) {
          getIt<DriverSessionCubit>().reset();
        }
        if (getIt.isRegistered<ActiveOrderStore>()) {
          getIt<ActiveOrderStore>().clear();
        }
      }
      if (activeRole != 'USER' && getIt.isRegistered<OrderPressureController>()) {
        getIt<OrderPressureController>().reset();
      }

      // 3. Persist fresh token pair & role metadata.
      await _tokenStorage.saveTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
      await _storageService.saveRoleMetadata(
        availableRoles: availableRoles,
        primaryRole: primaryRole,
        store: storeSummary,
        updateStore: true,
      );

      final localRole = localRoleForApiRole(activeRole);
      await _storageService.setUserRole(localRole);

      // 4. Restore customer-scoped in-memory stores from disk when returning to
      // USER mode so a prior role switch never leaves the cart/history empty
      // and causes subsequent writes to overwrite persisted disk snapshots.
      if (localRole == 'customer') {
        if (getIt.isRegistered<ShopCubit>()) {
          getIt<ShopCubit>().restoreForCurrentSession();
        }
        if (getIt.isRegistered<OrdersHistoryStore>()) {
          getIt<OrdersHistoryStore>().reloadFromDisk();
        }
      }

      // Re-sync FCM token in background with the fresh role session.
      if (getIt.isRegistered<FcmService>()) {
        unawaited(getIt<FcmService>().syncTokenWithBackend());
      }

      final route = homeRouteForApiRole(activeRole);
      if (navigate) {
        appRouter.go(route);
      }
      return Success(route);
    } on DioException catch (e) {
      return Failure(
        mapDioError(e, fallbackMessage: 'تعذر تبديل الوضع، تحقق من اتصالك بالإنترنت'),
      );
    } catch (_) {
      return const Failure('تعذر تبديل الوضع، حاول مرة أخرى');
    } finally {
      _switching = false;
    }
  }
}
