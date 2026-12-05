import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:injectable/injectable.dart';

import '../../features/customer_history/data/orders_history_store.dart';
import '../../features/driver_home/presentation/cubit/driver_session_cubit.dart';
import '../di/injection.dart';
import '../network/api_client.dart';
import '../network/api_endpoints.dart';
import '../network/result.dart';
import '../router/app_router.dart';
import '../widgets/app_dialog.dart';
import '../widgets/app_snackbar.dart';
import 'notification_store.dart';
import 'role_switch_service.dart';
import 'storage_service.dart';

/// Runs in a separate background isolate (app backgrounded/terminated), so it
/// must be top-level and re-initialize Firebase itself. Android shows the
/// system notification automatically for these; this only needs to persist
/// the message so it shows up in the in-app notification inbox later.
@pragma('vm:entry-point')
Future<void> fcmBackgroundHandler(RemoteMessage message) async {
  await persistRemoteMessage(message);
}

const _androidChannel = AndroidNotificationChannel(
  'tawseel_default',
  'إشعارات توصيل',
  description: 'إشعارات الطلبات وحالة الحساب',
  importance: Importance.high,
);

/// Broadcast topic the backend pushes app-wide notices to (maintenance
/// start/end today) — every install stays subscribed regardless of login
/// state, since these aren't user-specific.
const _broadcastTopic = 'all_users';

/// Owns FCM token lifecycle: permission request, retrieval, keeping the
/// backend in sync via POST /auth/refresh-fcmtoken, and showing a local
/// notification when a message arrives while the app is in the foreground
/// (FCM does not auto-display one in that state).
@lazySingleton
class FcmService {
  final ApiClient _apiClient;
  final NotificationStore _notificationStore;
  final OrdersHistoryStore _ordersHistoryStore;
  final StorageService _storageService;
  final FlutterLocalNotificationsPlugin _localNotifications =
      FlutterLocalNotificationsPlugin();

  FcmService(
    this._apiClient,
    this._notificationStore,
    this._ordersHistoryStore,
    this._storageService,
  );

  /// Guards against a second [initialize] stacking duplicate `onMessage`
  /// listeners — every push would then raise two local notifications.
  bool _initialized = false;
  bool _promptingRoleSwitch = false;

  /// Notifies the Store Orders screen to refresh immediately on foreground push.
  final ValueNotifier<int> storeOrdersChanged = ValueNotifier<int>(0);

  /// Last token fetched by [getToken]/[initialize], if any. Login/register
  /// read this instead of awaiting a fresh fetch, so a slow FCM registration
  /// (e.g. right after a fresh install) never blocks the login request —
  /// the real token gets synced to the backend once it's actually ready.
  String? cachedToken;

  Future<void> initialize() async {
    if (_initialized) return;
    _initialized = true;

    try {
      await FirebaseMessaging.instance.requestPermission().timeout(
        const Duration(seconds: 10),
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[fcm] permission request failed: $e');
    }

    // Fire-and-forget: populate cachedToken as soon as it's available
    // without making anything wait on it.
    unawaited(getToken());

    await _localNotifications
        .resolvePlatformSpecificImplementation<
          AndroidFlutterLocalNotificationsPlugin
        >()
        ?.createNotificationChannel(_androidChannel);
    await _localNotifications.initialize(
      settings: const InitializationSettings(
        android: AndroidInitializationSettings('@drawable/ic_stat_notify'),
        iOS: DarwinInitializationSettings(),
      ),
      onDidReceiveNotificationResponse: (details) {
        final raw = details.payload;
        if (raw == null || raw.isEmpty) return;
        try {
          final decoded = jsonDecode(raw);
          if (decoded is Map<String, dynamic>) {
            unawaited(_handleNotificationOpen(decoded));
          }
        } catch (_) {}
      },
    );

    FirebaseMessaging.onMessage.listen(_showLocalNotification);
    FirebaseMessaging.onMessageOpenedApp.listen(
      (message) => unawaited(_handleNotificationOpen(message.data)),
    );
    unawaited(
      FirebaseMessaging.instance.getInitialMessage().then((initial) {
        if (initial != null) {
          Future.delayed(
            const Duration(milliseconds: 1400),
            () => unawaited(_handleNotificationOpen(initial.data)),
          );
        }
      }),
    );
    FirebaseMessaging.instance.onTokenRefresh.listen(
      (_) => syncTokenWithBackend(),
    );

    try {
      await FirebaseMessaging.instance
          .subscribeToTopic(_broadcastTopic)
          .timeout(const Duration(seconds: 10));
    } catch (e) {
      if (kDebugMode) debugPrint('[fcm] topic subscribe failed: $e');
    }
  }

  Future<String?> getToken() async {
    try {
      final token = await FirebaseMessaging.instance.getToken().timeout(
        const Duration(seconds: 15),
      );
      cachedToken = token;
      return token;
    } catch (e) {
      if (kDebugMode) debugPrint('[fcm] getToken failed: $e');
      return null;
    }
  }

  /// Pushes the current device token to the backend. Safe to call
  /// unconditionally (login, session restore, token-refresh); no-ops without
  /// a current session or token.
  Future<void> syncTokenWithBackend() async {
    if (_storageService.isLoggingOut ||
        _storageService.getUserRole() == null ||
        _storageService.getUserId() == null) {
      return;
    }
    final generation = _storageService.sessionGeneration;
    final token = await getToken();
    if (token == null || !_storageService.isCurrentSession(generation)) return;
    try {
      await _apiClient.dio.post(
        ApiEndpoints.refreshFcmToken,
        data: {'fcmToken': token},
        options: Options(extra: {ApiClient.sessionGenerationKey: generation}),
      );
    } catch (e) {
      if (kDebugMode) debugPrint('[fcm] token sync failed: $e');
    }
  }

  void _showLocalNotification(RemoteMessage message) {
    // Any push while the app is foregrounded is order-related (accepted,
    // status change, cancelled...) — nudge the history/home/store/driver
    // screens to re-fetch regardless of whether this message carries a
    // displayable notification payload.
    _ordersHistoryStore.notifyOrdersChanged();
    final type = message.data['type']?.toString();
    if (type == 'STORE_NEW_ORDER' || type == 'STORE_ORDER_CANCELLED') {
      storeOrdersChanged.value++;
    } else if (type == 'SHOP_PREPARED' || type == 'NEW_ORDER') {
      if (getIt.isRegistered<DriverSessionCubit>() &&
          _storageService.getUserRole() == 'driver') {
        unawaited(getIt<DriverSessionCubit>().refreshNow());
      }
    }

    final notification = message.notification;
    if (notification == null) return;
    _notificationStore.add(NotificationStore.fromRemoteMessage(message));
    final payloadJson =
        message.data.isNotEmpty ? jsonEncode(message.data) : null;
    _localNotifications.show(
      id: notification.hashCode,
      title: notification.title,
      body: notification.body,
      payload: payloadJson,
      notificationDetails: NotificationDetails(
        android: AndroidNotificationDetails(
          _androidChannel.id,
          _androidChannel.name,
          channelDescription: _androidChannel.description,
          importance: Importance.high,
          icon: '@drawable/ic_stat_notify',
        ),
        iOS: const DarwinNotificationDetails(),
      ),
    );
  }

  Future<void> _handleNotificationOpen(Map<String, dynamic> data) async {
    final targetRole = data['targetRole']?.toString();
    if (targetRole == null || targetRole.isEmpty) return;

    final currentLocalRole = _storageService.getUserRole();
    final desiredLocalRole = RoleSwitchService.localRoleForApiRole(targetRole);
    if (currentLocalRole == null || currentLocalRole == desiredLocalRole) {
      if (desiredLocalRole == 'store') {
        storeOrdersChanged.value++;
        appRouter.go('/store/orders');
      } else if (desiredLocalRole == 'driver') {
        if (getIt.isRegistered<DriverSessionCubit>()) {
          unawaited(getIt<DriverSessionCubit>().refreshNow());
        }
        appRouter.go('/driver/home');
      }
      return;
    }

    if (!_storageService.getAvailableRoles().contains(targetRole)) return;
    if (_promptingRoleSwitch) return;

    final context = rootNavigatorKey.currentContext;
    if (context == null || !context.mounted) return;

    _promptingRoleSwitch = true;
    try {
      final isStore = targetRole == 'STORE';
      final confirmed = await AppDialog.confirm(
        context,
        title: isStore ? 'إشعار خاص بحساب المتجر' : 'إشعار خاص بوضع الكابتن',
        message: isStore
            ? 'وصل إشعار جديد لحساب المتجر. هل تريد التبديل إلى وضع المتجر الآن لعرض الطلبات؟'
            : 'وصل إشعار خاص بالكابتن. هل تريد التبديل إلى وضع الكابتن الآن؟',
        primaryLabel: isStore ? 'الانتقال للمتجر' : 'الانتقال للكابتن',
        secondaryLabel: 'لاحقاً',
      );
      if (confirmed != true) return;
      final res = await getIt<RoleSwitchService>().switchRole(targetRole);
      if (res is Failure<String> && context.mounted) {
        AppSnackbar.error(context, res.message);
      }
    } finally {
      _promptingRoleSwitch = false;
    }
  }
}
