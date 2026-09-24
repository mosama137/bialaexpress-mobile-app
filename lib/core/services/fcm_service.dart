import 'dart:async';

import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:injectable/injectable.dart';

import '../../features/customer_history/data/orders_history_store.dart';
import '../network/api_client.dart';
import '../network/api_endpoints.dart';
import 'notification_store.dart';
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
    );

    FirebaseMessaging.onMessage.listen(_showLocalNotification);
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

  // Future<String?> getToken() async {
  //   try {
  //     if (Platform.isIOS) {
  //       // 1. Request APNS permissions explicitly
  //       NotificationSettings settings = await FirebaseMessaging
  //           .instance
  //           .requestPermission();
  //       if (settings.authorizationStatus ==
  //           AuthorizationStatus.denied) {
  //         if (kDebugMode)
  //           debugPrint('[fcm] User denied notification permissions');
  //         return null;
  //       }

  //       // 2. Wait for APNS token to be available
  //       String? apnsToken = await FirebaseMessaging.instance
  //           .getAPNSToken();
  //       if (apnsToken == null) {
  //         // Retry delay if APNS token is still fetching on first launch
  //         await Future.delayed(const Duration(seconds: 2));
  //         apnsToken = await FirebaseMessaging.instance.getAPNSToken();
  //       }

  //       if (apnsToken == null) {
  //         if (kDebugMode)
  //           debugPrint('[fcm] APNS token still null after wait.');
  //         return null;
  //       }
  //     }

  //     // 3. Retrieve FCM token
  //     return await FirebaseMessaging.instance.getToken();
  //   } catch (e) {
  //     if (kDebugMode) debugPrint('[fcm] getToken failed: $e');
  //     return null;
  //   }
  // }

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
    // status change, cancelled...) — nudge the history/home screens to
    // re-fetch regardless of whether this message carries a displayable
    // notification payload (some backend pushes are data-only).
    _ordersHistoryStore.notifyOrdersChanged();

    final notification = message.notification;
    if (notification == null) return;
    _notificationStore.add(NotificationStore.fromRemoteMessage(message));
    _localNotifications.show(
      id: notification.hashCode,
      title: notification.title,
      body: notification.body,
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
}
