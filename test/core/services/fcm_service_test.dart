import 'dart:async';

import 'package:dio/dio.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/network/api_client.dart';
import 'package:tawseel/core/network/api_endpoints.dart';
import 'package:tawseel/core/services/fcm_service.dart';
import 'package:tawseel/core/services/notification_store.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';

class MockApiClient extends Mock implements ApiClient {}

class MockDio extends Mock implements Dio {}

class TestFcmService extends FcmService {
  TestFcmService(
    super.apiClient,
    super.notificationStore,
    super.ordersHistoryStore,
    super.storageService,
  );

  final pendingToken = Completer<String?>();
  int tokenRequests = 0;

  @override
  Future<String?> getToken() async {
    tokenRequests++;
    final token = await pendingToken.future;
    cachedToken = token;
    return token;
  }
}

void main() {
  late MockApiClient apiClient;
  late MockDio dio;
  late SharedPreferences prefs;
  late StorageService storage;
  late TestFcmService service;

  setUpAll(() {
    registerFallbackValue(Options());
  });

  setUp(() async {
    apiClient = MockApiClient();
    dio = MockDio();
    when(() => apiClient.dio).thenReturn(dio);
    when(
      () => dio.post(
        any(),
        data: any(named: 'data'),
        options: any(named: 'options'),
      ),
    ).thenAnswer(
      (_) async => Response(
        requestOptions: RequestOptions(path: ApiEndpoints.refreshFcmToken),
      ),
    );
    SharedPreferences.setMockInitialValues({
      'user_role': 'customer',
      'user_id': 1,
    });
    prefs = await SharedPreferences.getInstance();
    storage = StorageService(prefs);
    service = TestFcmService(
      apiClient,
      NotificationStore(prefs),
      OrdersHistoryStore(prefs),
      storage,
    );
  });

  test(
    'syncTokenWithBackend does not call the backend when no token is available',
    () async {
      service.pendingToken.complete(null);

      await service.syncTokenWithBackend();

      expect(service.tokenRequests, 1);
      verifyZeroInteractions(dio);
    },
  );

  for (final missingKeys in [
    ['user_role', 'user_id'],
    ['user_role'],
    ['user_id'],
  ]) {
    test('does not fetch or sync a token without $missingKeys', () async {
      for (final key in missingKeys) {
        await prefs.remove(key);
      }
      service.cachedToken = 'cached-device-token';
      service.pendingToken.complete('device-token');

      await service.syncTokenWithBackend();

      expect(service.tokenRequests, 0);
      expect(service.cachedToken, 'cached-device-token');
      verifyZeroInteractions(dio);
    });
  }

  test('does not fetch or sync a token while logging out', () async {
    storage.beginLogout();
    service.pendingToken.complete('device-token');

    await service.syncTokenWithBackend();

    expect(service.tokenRequests, 0);
    verifyZeroInteractions(dio);
  });

  for (final completeLogout in [false, true]) {
    test(
      'does not sync a token arriving ${completeLogout ? 'after' : 'during'} logout',
      () async {
        final sync = service.syncTokenWithBackend();
        expect(service.tokenRequests, 1);
        storage.beginLogout();
        if (completeLogout) {
          await storage.clearSession();
          storage.endLogout();
        }

        service.pendingToken.complete('device-token');
        await sync;

        expect(service.cachedToken, 'device-token');
        verifyZeroInteractions(dio);
      },
    );
  }

  test('does not sync a token arriving after an account switch', () async {
    final sync = service.syncTokenWithBackend();
    expect(service.tokenRequests, 1);
    await storage.saveUserProfile(
      userId: 2,
      fullName: 'Second user',
      phoneNumber: 'test-phone',
    );

    service.pendingToken.complete('device-token');
    await sync;

    expect(service.cachedToken, 'device-token');
    verifyZeroInteractions(dio);
  });

  test('syncs the token with the current session generation', () async {
    await storage.saveUserProfile(
      userId: 2,
      fullName: 'Current user',
      phoneNumber: 'test-phone',
    );
    final generation = storage.sessionGeneration;
    final sync = service.syncTokenWithBackend();
    expect(service.tokenRequests, 1);
    verifyZeroInteractions(dio);

    service.pendingToken.complete('device-token');
    await sync;

    final options =
        verify(
              () => dio.post(
                ApiEndpoints.refreshFcmToken,
                data: {'fcmToken': 'device-token'},
                options: captureAny(named: 'options'),
              ),
            ).captured.single
            as Options;
    expect(options.extra, {ApiClient.sessionGenerationKey: generation});
    expect(service.cachedToken, 'device-token');
    verifyNoMoreInteractions(dio);
  });

  group('NotificationStore imageUrl extraction & persistence', () {
    test('extracts imageUrl from android notification or data fallback', () {
      final fromAndroid = RemoteMessage.fromMap({
        'notification': {
          'title': 'عرض',
          'body': 'تفاصيل',
          'android': {'imageUrl': 'https://130.110.247.98/img/temp-notifications/a.jpg'},
        },
      });
      expect(
        NotificationStore.extractImageUrl(fromAndroid),
        'https://130.110.247.98/img/temp-notifications/a.jpg',
      );

      final fromData = RemoteMessage.fromMap({
        'notification': {'title': 'عرض', 'body': 'تفاصيل'},
        'data': {'imageUrl': 'https://130.110.247.98/img/temp-notifications/b.jpg'},
      });
      expect(
        NotificationStore.extractImageUrl(fromData),
        'https://130.110.247.98/img/temp-notifications/b.jpg',
      );

      final invalidScheme = RemoteMessage.fromMap({
        'notification': {'title': 'عرض', 'body': 'تفاصيل'},
        'data': {'imageUrl': 'file:///etc/passwd'},
      });
      expect(NotificationStore.extractImageUrl(invalidScheme), isNull);
    });

    test('round-trips imageUrl through NotificationStore JSON storage', () async {
      final store = NotificationStore(prefs);
      await store.add(
        AppNotification(
          title: 'عرض بالصورة',
          body: 'خصم اليوم',
          receivedAt: DateTime(2026, 12, 8, 14, 0),
          imageUrl: 'https://130.110.247.98/img/temp-notifications/c.jpg',
        ),
      );
      final items = store.readAll();
      expect(items, hasLength(1));
      expect(
        items.first.imageUrl,
        'https://130.110.247.98/img/temp-notifications/c.jpg',
      );
    });
  });
}
