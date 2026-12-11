import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_local_notifications/flutter_local_notifications.dart';
import 'package:injectable/injectable.dart';

import '../di/injection.dart';
import '../network/api_client.dart';
import '../network/api_endpoints.dart';
import '../network/result.dart';
import 'notification_store.dart';
import 'role_switch_service.dart';
import 'session_lifecycle_hooks.dart';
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
  final OrdersChangeNotifier _ordersHistoryStore;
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
  bool _topicSubscribed = false;
  Future<void>? _topicSubscribeInFlight;

  /// Dedicated unauthenticated client for fetching remote notification images
  /// on Android foreground display without sending API auth headers.
  final Dio _imageDownloadDio = Dio(
    BaseOptions(
      connectTimeout: const Duration(seconds: 5),
      receiveTimeout: const Duration(seconds: 6),
      responseType: ResponseType.bytes,
    ),
  );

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

    FirebaseMessaging.onMessage.listen(
      (message) => unawaited(_showLocalNotification(message)),
    );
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
    FirebaseMessaging.instance.onTokenRefresh.listen((_) {
      unawaited(syncTokenWithBackend());
      unawaited(_ensureTopicSubscribed());
    });

    unawaited(_ensureTopicSubscribed());
  }

  /// Subscribes this device to [_broadcastTopic] once APNs (on iOS) and FCM
  /// are ready. Retried automatically on token refresh and backend sync if a
  /// previous startup attempt failed (e.g. offline launch or iOS APNs delay).
  Future<void> _ensureTopicSubscribed() {
    if (_topicSubscribed) return Future.value();
    final existing = _topicSubscribeInFlight;
    if (existing != null) return existing;

    final future = _subscribeToBroadcastTopic();
    _topicSubscribeInFlight = future;
    future.whenComplete(() {
      if (identical(_topicSubscribeInFlight, future)) {
        _topicSubscribeInFlight = null;
      }
    });
    return future;
  }

  Future<void> _subscribeToBroadcastTopic() async {
    try {
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        // iOS rejects subscribeToTopic with `apns-token-not-set` if called
        // before APNs delivers the device token after permission grant.
        String? apnsToken;
        for (var attempt = 0; attempt < 6; attempt++) {
          apnsToken = await FirebaseMessaging.instance
              .getAPNSToken()
              .timeout(const Duration(seconds: 5));
          if (apnsToken != null && apnsToken.isNotEmpty) break;
          await Future<void>.delayed(const Duration(milliseconds: 1500));
        }
        if (apnsToken == null || apnsToken.isEmpty) {
          if (kDebugMode) {
            debugPrint('[fcm] APNs token unavailable; will retry topic subscribe later');
          }
          return;
        }
      }

      await FirebaseMessaging.instance
          .subscribeToTopic(_broadcastTopic)
          .timeout(const Duration(seconds: 10));
      _topicSubscribed = true;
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
    if (_initialized && !_topicSubscribed) {
      unawaited(_ensureTopicSubscribed());
    }
  }

  @visibleForTesting
  static bool isTrustedNotificationImageUrl(String imageUrl) {
    final uri = Uri.tryParse(imageUrl.trim());
    return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
  }

  Future<Uint8List?> _downloadNotificationImage(String imageUrl) async {
    if (!isTrustedNotificationImageUrl(imageUrl)) return null;
    try {
      final response = await _imageDownloadDio.get<List<int>>(imageUrl.trim());
      final data = response.data;
      if (data == null || data.isEmpty || data.length > 2 * 1024 * 1024) {
        return null;
      }
      return Uint8List.fromList(data);
    } catch (e) {
      if (kDebugMode) debugPrint('[fcm] image download failed: $e');
      return null;
    }
  }

  Future<void> _showLocalNotification(RemoteMessage message) async {
    // Any push while the app is foregrounded is order-related (accepted,
    // status change, cancelled...) — nudge the history/home/store/driver
    // screens to re-fetch regardless of whether this message carries a
    // displayable notification payload.
    _ordersHistoryStore.notifyOrdersChanged();
    final hooks = getIt.isRegistered<SessionLifecycleHooks>()
        ? getIt<SessionLifecycleHooks>()
        : null;
    final type = message.data['type']?.toString();
    if (type == 'STORE_NEW_ORDER' || type == 'STORE_ORDER_CANCELLED') {
      storeOrdersChanged.value++;
    } else if (type == 'SHOP_PREPARED' || type == 'NEW_ORDER') {
      if (_storageService.getUserRole() == 'driver' &&
          hooks?.onRefreshDriverSession != null) {
        unawaited(hooks!.onRefreshDriverSession!());
      }
    }

    final notification = message.notification;
    if (notification == null) return;
    _notificationStore.add(NotificationStore.fromRemoteMessage(message));

    // iOS AppDelegate.willPresent already displays the native system banner
    // (including rich attachments from ImageNotification). Only Android needs
    // flutter_local_notifications for foreground presentation.
    if (defaultTargetPlatform == TargetPlatform.iOS) return;

    StyleInformation? androidStyle;
    final imageUrl = NotificationStore.extractImageUrl(message);
    if (imageUrl != null) {
      final bytes = await _downloadNotificationImage(imageUrl);
      if (bytes != null) {
        final bitmap = ByteArrayAndroidBitmap(bytes);
        androidStyle = BigPictureStyleInformation(
          bitmap,
          largeIcon: bitmap,
          contentTitle: notification.title,
          summaryText: notification.body,
          hideExpandedLargeIcon: true,
          showBigPictureWhenCollapsed: true,
        );
      }
    }

    final payloadJson =
        message.data.isNotEmpty ? jsonEncode(message.data) : null;
    await _localNotifications.show(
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
          priority: Priority.high,
          icon: '@drawable/ic_stat_notify',
          styleInformation: androidStyle,
        ),
        iOS: const DarwinNotificationDetails(),
      ),
    );
  }

  Future<void> _handleNotificationOpen(Map<String, dynamic> data) async {
    final targetRole = data['targetRole']?.toString();
    if (targetRole == null || targetRole.isEmpty) return;

    final hooks = getIt.isRegistered<SessionLifecycleHooks>()
        ? getIt<SessionLifecycleHooks>()
        : null;
    final currentLocalRole = _storageService.getUserRole();
    final desiredLocalRole = RoleSwitchService.localRoleForApiRole(targetRole);
    if (currentLocalRole == null || currentLocalRole == desiredLocalRole) {
      if (desiredLocalRole == 'store') {
        storeOrdersChanged.value++;
        hooks?.onNavigate?.call('/store/orders');
      } else if (desiredLocalRole == 'driver') {
        if (hooks?.onRefreshDriverSession != null) {
          unawaited(hooks!.onRefreshDriverSession!());
        }
        hooks?.onNavigate?.call('/driver/home');
      }
      return;
    }

    if (!_storageService.getAvailableRoles().contains(targetRole)) return;
    if (_promptingRoleSwitch || hooks?.onConfirmAction == null) return;

    _promptingRoleSwitch = true;
    try {
      final isStore = targetRole == 'STORE';
      final confirmed = await hooks!.onConfirmAction!(
        title: isStore ? 'إشعار خاص بحساب المتجر' : 'إشعار خاص بوضع الكابتن',
        message: isStore
            ? 'وصل إشعار جديد لحساب المتجر. هل تريد التبديل إلى وضع المتجر الآن لعرض الطلبات؟'
            : 'وصل إشعار خاص بالكابتن. هل تريد التبديل إلى وضع الكابتن الآن؟',
        primaryLabel: isStore ? 'الانتقال للمتجر' : 'الانتقال للكابتن',
        secondaryLabel: 'لاحقاً',
      );
      if (!confirmed) return;
      final res = await getIt<RoleSwitchService>().switchRole(targetRole);
      if (res is Failure<String>) {
        hooks.onShowError?.call(res.message);
      }
    } finally {
      _promptingRoleSwitch = false;
    }
  }
}
