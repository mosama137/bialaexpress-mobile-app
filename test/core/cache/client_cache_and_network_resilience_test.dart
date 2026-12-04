import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/cache_store.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/map_dio_error.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/utils/retry_scheduler.dart';
import 'package:tawseel/features/customer_history/data/datasources/order_remote_datasource.dart';
import 'package:tawseel/features/customer_history/data/models/order_list_response_model.dart';
import 'package:tawseel/features/customer_history/data/models/order_summary_model.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/data/repositories/order_repository_impl.dart';
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';
import 'package:tawseel/features/customer_history/domain/usecases/list_orders_usecase.dart';
import 'package:tawseel/features/customer_home/domain/entities/ad.dart';
import 'package:tawseel/features/customer_home/domain/repositories/ads_repository.dart';
import 'package:tawseel/features/customer_home/domain/usecases/get_ads_usecase.dart';
import 'package:tawseel/features/customer_home/presentation/cubit/ads_cubit.dart';
import 'package:tawseel/features/customer_home/presentation/cubit/home_cubit.dart';
import 'package:tawseel/features/customer_home/presentation/cubit/home_state.dart';
import 'package:tawseel/features/customer_pricing/domain/entities/client_pricing.dart';
import 'package:tawseel/features/customer_pricing/domain/repositories/pricing_repository.dart';
import 'package:tawseel/features/customer_pricing/domain/usecases/get_pricing_usecase.dart';
import 'package:tawseel/features/customer_pricing/presentation/cubit/pricing_cubit.dart';
import 'package:tawseel/features/customer_pricing/presentation/cubit/pricing_state.dart';
import 'package:tawseel/features/customer_products/domain/entities/catalog_product.dart';
import 'package:tawseel/features/customer_products/domain/repositories/products_repository.dart';
import 'package:tawseel/features/customer_products/domain/usecases/get_products_usecase.dart';
import 'package:tawseel/features/customer_products/presentation/cubit/product_catalog_cubit.dart';
import 'package:tawseel/features/customer_products/presentation/cubit/product_catalog_state.dart';

class _MockOrderRemote extends Mock implements OrderRemoteDataSource {}

class _MockListOrdersUseCase extends Mock implements ListOrdersUseCase {}

class _MockCacheManager extends Mock implements BaseCacheManager {}

class _QueuedPricingRepo implements PricingRepository {
  _QueuedPricingRepo(this._responses);
  final List<Result<ClientPricing>> _responses;
  int calls = 0;

  @override
  Future<Result<ClientPricing>> getPricing() async {
    final i = calls < _responses.length ? calls : _responses.length - 1;
    calls++;
    return _responses[i];
  }
}

class _QueuedProductsRepo implements ProductsRepository {
  _QueuedProductsRepo(this._responses);
  final List<Result<CatalogProductBatch>> _responses;
  int calls = 0;

  @override
  Future<Result<CatalogProductBatch>> getProducts(
    String category, {
    int? storeId,
    String? cacheId,
  }) async {
    final i = calls < _responses.length ? calls : _responses.length - 1;
    calls++;
    return _responses[i];
  }

  @override
  Future<Result<List<CatalogProduct>>> getOffers() async => const Success([]);
}

class _QueuedAdsRepo implements AdsRepository {
  _QueuedAdsRepo(this._responses);
  final List<Result<List<Ad>>> _responses;
  int calls = 0;

  @override
  Future<Result<List<Ad>>> getAds() async {
    final i = calls < _responses.length ? calls : _responses.length - 1;
    calls++;
    return _responses[i];
  }
}

OrderSummaryModel _orderModel(int id) => OrderSummaryModel(
  id: id,
  formattedOrderId: '#SHP-$id',
  type: 'SHIPPING',
  status: 'PENDING',
  deliveryCost: 15,
  address: null,
  from: 'بيلا',
  to: 'كفر الشيخ',
  receiverPhone: '01000000000',
  receiverName: 'عميل',
  notes: null,
  createdAt: DateTime.utc(2026, 12, 1),
);

const _samplePricing = ClientPricing(
  serviceAreaId: 'BILLA',
  serviceAreaName: 'بيلا',
  shopping: [ShopPricingTier(shopCount: 1, deliveryCost: 20)],
  internal: ShippingPrice(deliveryCost: 15, deliveryCostCents: 1500),
  external: [ShippingRoute(from: 'بيلا', to: 'المنصورة', deliveryCost: 60)],
);

void main() {
  group('OrderRepositoryImpl cache key & transport fallback', () {
    test('limit=3 home read does not overwrite limit=20 history cache', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final remote = _MockOrderRemote();
      final cache = CacheStore(prefs);
      final history = OrdersHistoryStore(prefs);
      final storage = StorageService(prefs);
      final connectivity = ConnectivityCubit(
        initial: ConnectivityResult.wifi,
        stream: const Stream.empty(),
      );
      addTearDown(connectivity.close);
      final repo = OrderRepositoryImpl(
        remote,
        cache,
        connectivity,
        history,
        storage,
      );

      when(() => remote.listOrders(page: 1, limit: 20)).thenAnswer(
        (_) async => OrderListResponseModel(
          orders: List.generate(10, (i) => _orderModel(i + 1)),
          totalPages: 1,
        ),
      );
      when(() => remote.listOrders(page: 1, limit: 3)).thenAnswer(
        (_) async => OrderListResponseModel(
          orders: List.generate(3, (i) => _orderModel(i + 1)),
          totalPages: 1,
        ),
      );

      await repo.listOrders(page: 1, limit: 20);
      await repo.listOrders(page: 1, limit: 3);

      final historyCached = await cache.read(
        OrderRepositoryImpl.historyCacheKey,
        (j) => j,
      );
      expect((historyCached!.value['orders'] as List).length, 10);
    });

    test(
      'transport error while device reads online falls back to cache with cachedAt',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final remote = _MockOrderRemote();
        final cache = CacheStore(prefs);
        final history = OrdersHistoryStore(prefs);
        final storage = StorageService(prefs);
        final connectivity = ConnectivityCubit(
          initial: ConnectivityResult.wifi,
          stream: const Stream.empty(),
        );
        addTearDown(connectivity.close);
        final repo = OrderRepositoryImpl(
          remote,
          cache,
          connectivity,
          history,
          storage,
        );

        await cache.save(OrderRepositoryImpl.historyCacheKey, {
          'orders': [_orderModel(9).toEntity().toJson()],
        });
        when(() => remote.listOrders(page: 1, limit: 20)).thenThrow(
          DioException(
            requestOptions: RequestOptions(path: '/orders'),
            type: DioExceptionType.unknown,
            error: const SocketException('Network unreachable'),
          ),
        );

        final result = await repo.listOrders(page: 1, limit: 20);
        expect(result, isA<Success<List<RemoteOrderSummary>>>());
        final success = result as Success<List<RemoteOrderSummary>>;
        expect(success.data.single.id, 9);
        expect(success.cachedAt, isNotNull);
      },
    );
  });

  group('mapDioError transport classification', () {
    test('unknown DioException wrapping SocketException maps to connectivity message', () {
      final error = DioException(
        requestOptions: RequestOptions(path: '/x'),
        type: DioExceptionType.unknown,
        error: const SocketException('Connection reset by peer'),
      );
      expect(isNetworkTransportError(error), isTrue);
      expect(mapDioError(error), 'تحقق من اتصال الإنترنت');
    });
  });

  group('PricingCubit stale-while-revalidate & disk cache', () {
    test('hydrates from disk and preserves PricingLoaded on forced refresh failure', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService(await SharedPreferences.getInstance());
      await storage.saveUserProfile(
        userId: 1,
        fullName: 'أحمد',
        phoneNumber: '01000000000',
        serviceAreaId: 'BILLA',
        updateServiceArea: true,
      );

      final initialRepo = _QueuedPricingRepo([const Success(_samplePricing)]);
      final first = PricingCubit(GetPricingUseCase(initialRepo), storage);
      await Future<void>.delayed(Duration.zero);
      expect(first.state, const PricingLoaded(_samplePricing));
      await first.close();

      final failingRepo = _QueuedPricingRepo([
        const Failure('تحقق من اتصال الإنترنت'),
      ]);
      final second = PricingCubit(
        GetPricingUseCase(failingRepo),
        storage,
        RetryScheduler(maxAttempts: 0),
      );
      addTearDown(second.close);

      // Hydrated immediately before network completes.
      expect(second.state, const PricingLoaded(_samplePricing));

      await second.load(force: true);
      // Still PricingLoaded — transient refresh failure must not break checkout.
      expect(second.state, const PricingLoaded(_samplePricing));
    });

    test('clears cached pricing when user changes service area', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService(await SharedPreferences.getInstance());
      await storage.saveUserProfile(
        userId: 1,
        fullName: 'أحمد',
        phoneNumber: '01000000000',
        serviceAreaId: 'BILLA',
        updateServiceArea: true,
      );
      await storage.saveClientPricingJson('{"serviceAreaId":"BILLA"}');
      expect(storage.getClientPricingJson(), isNotNull);

      await storage.saveUserProfile(
        userId: 1,
        fullName: 'أحمد',
        phoneNumber: '01000000000',
        serviceAreaId: 'OTHER',
        updateServiceArea: true,
      );
      expect(storage.getClientPricingJson(), isNull);
    });
  });

  group('Catalog LRU & freshness TTL', () {
    test('StorageService evicts oldest catalogs past maxCachedCatalogs', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService(await SharedPreferences.getInstance());
      const total = StorageService.maxCachedCatalogs + 3;
      for (var i = 1; i <= total; i++) {
        await storage.saveProductCatalogJson('SUPERMARKET', '{"i":$i}', i);
      }

      // Oldest 3 entries evicted; newest maxCachedCatalogs retained.
      expect(storage.getProductCatalogJson('SUPERMARKET', 1), isNull);
      expect(storage.getProductCatalogJson('SUPERMARKET', 2), isNull);
      expect(storage.getProductCatalogJson('SUPERMARKET', 3), isNull);
      expect(storage.getProductCatalogJson('SUPERMARKET', 4), isNotNull);
      expect(storage.getProductCatalogJson('SUPERMARKET', total), isNotNull);
    });

    test('ProductCatalogCubit skips network within freshTtl unless forced', () async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService(await SharedPreferences.getInstance());
      final fixedNow = DateTime(2026, 12, 4, 12, 0, 0);
      await storage.saveProductCatalogJson(
        'SUPERMARKET',
        jsonEncode({
          'version': 2,
          'cacheId': 'etag-1',
          'storeId': 5,
          'fetchedAt': fixedNow.subtract(const Duration(seconds: 30)).toIso8601String(),
          'items': [
            {
              'id': 10,
              'category': 'SUPERMARKET',
              'storeId': 5,
              'name': 'سكر',
              'imgUrl': '',
            },
          ],
        }),
        5,
      );

      final repo = _QueuedProductsRepo([
        const Success(
          CatalogProductBatch(
            cacheId: 'etag-2',
            products: [
              CatalogProduct(
                id: 11,
                category: 'SUPERMARKET',
                storeId: 5,
                name: 'شاي',
                imgUrl: '',
              ),
            ],
          ),
        ),
      ]);
      final cubit = ProductCatalogCubit(
        GetProductsUseCase(repo),
        storage,
        now: () => fixedNow,
      );
      addTearDown(cubit.close);

      await cubit.load('SUPERMARKET', storeId: 5);
      expect(repo.calls, 0);
      expect(cubit.state.status, ProductCatalogStatus.loaded);
      expect(cubit.state.products.single.name, 'سكر');

      await cubit.load('SUPERMARKET', storeId: 5, forceRefresh: true);
      expect(repo.calls, 1);
      expect(cubit.state.products.single.name, 'شاي');
    });
  });

  group('Connectivity auto-recovery for HomeCubit and AdsCubit', () {
    test('HomeCubit retries automatically when connectivity returns online', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final store = OrdersHistoryStore(prefs);
      final controller = StreamController<List<ConnectivityResult>>.broadcast();
      final connectivity = ConnectivityCubit(
        initial: ConnectivityResult.none,
        stream: controller.stream,
      );
      addTearDown(() async {
        await connectivity.close();
        await controller.close();
      });

      final listOrders = _MockListOrdersUseCase();
      var callCount = 0;
      when(() => listOrders.call(page: 1, limit: 3)).thenAnswer((_) async {
        callCount++;
        if (callCount == 1) return const Failure('تحقق من اتصال الإنترنت');
        return Success([_orderModel(55).toEntity()]);
      });

      final cubit = HomeCubit(
        listOrders,
        store,
        RetryScheduler(connectivity: connectivity),
      );
      addTearDown(cubit.close);

      await cubit.loadRecentActivities();
      expect(cubit.state, const HomeLoaded([]));

      controller.add([ConnectivityResult.wifi]);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(callCount, 2);
      expect((cubit.state as HomeLoaded).activities.single.orderId, '55');
    });

    test('AdsCubit uses AppImageCacheManager.active and retries when connectivity returns online', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final cache = CacheStore(prefs);
      final mockCacheManager = _MockCacheManager();
      CachedNetworkImageProvider.defaultCacheManager = mockCacheManager;
      when(() => mockCacheManager.getFileFromCache(any())).thenAnswer((_) async => null);
      when(() => mockCacheManager.downloadFile(any())).thenThrow(Exception('skip net'));

      final controller = StreamController<List<ConnectivityResult>>.broadcast();
      final connectivity = ConnectivityCubit(
        initial: ConnectivityResult.none,
        stream: controller.stream,
      );
      addTearDown(() async {
        await connectivity.close();
        await controller.close();
      });

      final repo = _QueuedAdsRepo([
        const Failure('تحقق من اتصال الإنترنت'),
        const Success([Ad(id: 1, imgUrl: 'https://example.test/ad.webp')]),
      ]);
      final cubit = AdsCubit(
        GetAdsUseCase(repo),
        cache,
        RetryScheduler(connectivity: connectivity),
      );
      addTearDown(cubit.close);

      await Future<void>.delayed(const Duration(milliseconds: 20));
      expect(cubit.state, isEmpty);

      controller.add([ConnectivityResult.mobile]);
      await Future<void>.delayed(const Duration(milliseconds: 20));

      expect(repo.calls, 2);
      expect(cubit.state.length, 1);
      verify(() => mockCacheManager.getFileFromCache('https://example.test/ad.webp')).called(1);
    });
  });
}
