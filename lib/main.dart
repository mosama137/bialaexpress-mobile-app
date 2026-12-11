import 'dart:async';
import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'app.dart';
import 'core/cache/app_image_cache_manager.dart';
import 'core/di/injection.dart';
import 'core/network/api_endpoints.dart';
import 'core/services/fcm_service.dart';
import 'core/services/storage_service.dart';
import 'core/storage/token_storage.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  AppImageCacheManager.installAsDefault();
  if (kDebugMode && (ApiConfig.baseUrl.isEmpty || ApiConfig.appToken.isEmpty)) {
    debugPrint(
      '[ApiConfig] Missing API_BASE_URL or APP_TOKEN. Pass --dart-define-from-file=.env when running/building.',
    );
  }
  if (defaultTargetPlatform == TargetPlatform.android) {
    await SystemChrome.setEnabledSystemUIMode(SystemUiMode.edgeToEdge);
  }
  // Info.plist keeps iPhones portrait-only and permits iPad rotation/multitasking.

  // Firebase project setup is local/offline-safe, but guard it anyway so a
  // flaky first launch can never keep the app stuck on a black screen.
  try {
    await Firebase.initializeApp().timeout(const Duration(seconds: 10));
    FirebaseMessaging.onBackgroundMessage(fcmBackgroundHandler);
  } catch (e) {
    if (kDebugMode) debugPrint('[main] Firebase init failed/skipped: $e');
  }

  await configureDependencies();

  // Wipe orphan tokens/profile data left behind if the app was terminated
  // midway through multi-role selection before a role was chosen.
  final storage = getIt<StorageService>();
  if (storage.getUserRole() == null) {
    final tokenStorage = getIt<TokenStorage>();
    final hasOrphanTokens =
        await tokenStorage.getToken() != null ||
        await tokenStorage.getRefreshToken() != null;
    if (hasOrphanTokens || storage.getUserId() != null) {
      await tokenStorage.clearToken();
      await storage.clearSession();
    }
  }

  runApp(const App());

  // FCM setup needs the network (permission + topic subscription) and must
  // never block the first frame — run it after the app is already on screen.
  unawaited(getIt<FcmService>().initialize());
}
