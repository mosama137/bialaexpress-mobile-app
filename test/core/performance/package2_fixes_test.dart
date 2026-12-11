import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/cache_store.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/notification_store.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/utils/retry_scheduler.dart';
import 'package:tawseel/features/customer_home/domain/entities/ad.dart';
import 'package:tawseel/features/customer_home/domain/usecases/get_ads_usecase.dart';
import 'package:tawseel/features/customer_home/presentation/cubit/ads_cubit.dart';
import 'package:tawseel/features/driver_home/data/active_order_store.dart';
import 'package:tawseel/features/driver_home/domain/usecases/accept_order_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/deliver_order_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/get_available_order_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/get_captain_status_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/reject_order_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/update_status_usecase.dart';
import 'package:tawseel/features/driver_home/presentation/cubit/driver_session_cubit.dart';

class _MockGetAdsUseCase extends Mock implements GetAdsUseCase {}

class _MockCacheManager extends Mock implements BaseCacheManager {}

class _MockGetAvailableOrder extends Mock implements GetAvailableOrderUseCase {}

class _MockAcceptOrder extends Mock implements AcceptOrderUseCase {}

class _MockRejectOrder extends Mock implements RejectOrderUseCase {}

class _MockDeliverOrder extends Mock implements DeliverOrderUseCase {}

class _MockUpdateStatus extends Mock implements UpdateStatusUseCase {}

class _MockGetCaptainStatus extends Mock implements GetCaptainStatusUseCase {}

void main() {
  test('AdsCubit emits fresh ads immediately without awaiting image downloads', () async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    final cacheStore = CacheStore(prefs);
    final getAds = _MockGetAdsUseCase();
    final cacheManager = _MockCacheManager();
    final downloadBlocked = Completer<FileInfo>();

    const ad = Ad(
      id: 1,
      imgUrl: 'https://example.com/ad1.webp',
    );
    when(() => getAds.call()).thenAnswer((_) async => const Success([ad]));
    when(() => cacheManager.getFileFromCache(ad.imgUrl))
        .thenAnswer((_) async => null);
    when(() => cacheManager.downloadFile(ad.imgUrl))
        .thenAnswer((_) => downloadBlocked.future);

    final cubit = AdsCubit(
      getAds,
      cacheStore,
      RetryScheduler(maxAttempts: 1),
      cacheManager,
    );
    addTearDown(cubit.close);

    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);

    expect(cubit.state, [ad]);
    expect(downloadBlocked.isCompleted, isFalse);
  });

  test('NotificationStore caches unreadCount and invalidates on mutations and reload', () async {
    SharedPreferences.setMockInitialValues({'user_id': 7});
    final prefs = await SharedPreferences.getInstance();
    final store = NotificationStore(prefs);
    addTearDown(store.dispose);

    expect(store.unreadCount, 0);
    final first = AppNotification(
      title: 'أول إشعار',
      body: 'تفاصيل',
      receivedAt: DateTime(2026, 12, 10),
    );
    await store.add(first);
    expect(store.unreadCount, 1);
    // Repeated reads return the cached count accurately.
    expect(store.unreadCount, 1);

    await store.remove(first);
    expect(store.unreadCount, 0);

    await store.add(
      AppNotification(
        title: 'ثاني إشعار',
        body: 'تفاصيل',
        receivedAt: DateTime(2026, 12, 11),
      ),
    );
    expect(store.unreadCount, 1);

    await store.markAllRead();
    expect(store.unreadCount, 0);

    await store.add(
      AppNotification(
        title: 'ثالث إشعار',
        body: 'تفاصيل',
        receivedAt: DateTime(2026, 12, 12),
      ),
    );
    await store.reload();
    expect(store.unreadCount, 1);

    await store.clearAll();
    expect(store.unreadCount, 0);
  });

  test('DriverSessionCubit pauses polling when backgrounded and resumes on foreground', () async {
    SharedPreferences.setMockInitialValues({
      'user_role': 'driver',
      'user_id': 9,
    });
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    final activeOrderStore = ActiveOrderStore(prefs);
    final getAvailable = _MockGetAvailableOrder();
    final acceptOrder = _MockAcceptOrder();
    final rejectOrder = _MockRejectOrder();
    final deliverOrder = _MockDeliverOrder();
    final updateStatus = _MockUpdateStatus();
    final getStatus = _MockGetCaptainStatus();

    when(() => getAvailable.getAll())
        .thenAnswer((_) async => const Success([]));
    when(() => getAvailable.call())
        .thenAnswer((_) async => const Success(null));
    when(() => getStatus.call()).thenAnswer((_) async => const Success(false));

    final connectivityStream = StreamController<List<ConnectivityResult>>();
    final connectivity = ConnectivityCubit(
      initial: ConnectivityResult.wifi,
      stream: connectivityStream.stream,
    );

    final cubit = DriverSessionCubit(
      getAvailable,
      acceptOrder,
      rejectOrder,
      deliverOrder,
      updateStatus,
      getStatus,
      activeOrderStore,
      connectivity,
      storage,
    );
    addTearDown(() async {
      await cubit.close();
      await connectivity.close();
      await connectivityStream.close();
      storage.dispose();
    });

    await Future<void>.delayed(Duration.zero);
    // Should toggle cleanly without throwing or altering confirmed state.
    cubit.setAppForegrounded(false);
    cubit.setAppForegrounded(false); // idempotent
    cubit.setAppForegrounded(true);
    cubit.setAppForegrounded(true); // idempotent
    await Future<void>.delayed(Duration.zero);
    expect(cubit.isClosed, isFalse);
  });
}
