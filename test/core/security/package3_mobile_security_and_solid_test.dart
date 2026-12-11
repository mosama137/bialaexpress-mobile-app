import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/models/store_summary.dart';
import 'package:tawseel/core/network/api_endpoints.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/fcm_service.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/utils/in_app_browser.dart';
import 'package:tawseel/core/widgets/role_switch_card.dart';
import 'package:tawseel/features/customer_home/data/offers_cache_store.dart';
import 'package:tawseel/features/customer_home/presentation/cubit/offers_cubit.dart';
import 'package:tawseel/features/customer_products/domain/entities/catalog_product.dart';
import 'package:tawseel/features/customer_products/domain/repositories/products_repository.dart';
import 'package:tawseel/features/store/data/models/store_models.dart';
import 'package:tawseel/features/store/domain/repositories/store_repository.dart';
import 'package:tawseel/features/store/presentation/cubit/store_account_cubit.dart';

class _FakeProductsRepository implements ProductsRepository {
  Result<List<CatalogProduct>> offersResult;

  _FakeProductsRepository(this.offersResult);

  @override
  Future<Result<CatalogProductBatch>> getProducts(
    String category, {
    int? storeId,
    String? cacheId,
  }) async => const Success(
    CatalogProductBatch(isNotModified: false, products: []),
  );

  @override
  Future<Result<List<CatalogProduct>>> getOffers() async => offersResult;
}

class _FakeStoreRepository implements StoreRepository {
  Result<StoreSummary> profileResult;

  _FakeStoreRepository(this.profileResult);

  @override
  Future<Result<StoreSummary>> getProfile() async => profileResult;

  @override
  Future<Result<List<StoreOrderModel>>> getOrders({
    required String tab,
    int page = 1,
    int limit = 30,
  }) async => const Success([]);

  @override
  Future<Result<DateTime>> markOrderPrepared(int shopOrderId) async =>
      Success(DateTime.now());

  @override
  Future<Result<List<StoreSubcategoryModel>>> getSubcategories() async =>
      const Success([]);

  @override
  Future<Result<List<StoreProductModel>>> getProducts({
    String? search,
    int? subcategoryId,
  }) async => const Success([]);

  @override
  Future<Result<void>> createProduct({
    required String name,
    String? price,
    String? compareAtPrice,
    int? subcategoryId,
    bool isActive = true,
    String? imagePath,
  }) async => const Success(null);

  @override
  Future<Result<void>> updateProduct(
    int id, {
    required String name,
    String? price,
    String? compareAtPrice,
    int? subcategoryId,
    bool? isActive,
    String? imagePath,
    bool removeImage = false,
  }) async => const Success(null);

  @override
  Future<Result<void>> toggleProductStatus(int id, bool isActive) async =>
      const Success(null);

  @override
  Future<Result<void>> setProductOffer(
    int id, {
    required String offerPrice,
    DateTime? offerExpiresAt,
  }) async => const Success(null);

  @override
  Future<Result<void>> deleteProductOffer(int id) async => const Success(null);

  @override
  Future<Result<void>> deleteProduct(int id) async => const Success(null);
}

void main() {
  tearDown(() async {
    await getIt.reset();
    dotenv.clean();
  });

  group('Mobile Security Guards', () {
    test('isAllowedInAppUri allows HTTPS hosts and rejects insecure schemes', () {
      expect(
        isAllowedInAppUri(Uri.parse('https://example.com/privacy')),
        isTrue,
      );
      expect(
        isAllowedInAppUri(Uri.parse('http://example.com/privacy')),
        isFalse,
      );
      expect(isAllowedInAppUri(Uri.parse('javascript:alert(1)')), isFalse);
      expect(isAllowedInAppUri(Uri.parse('tel:01000000000')), isFalse);
      expect(isAllowedInAppUri(Uri.parse('https://')), isFalse);
      expect(isAllowedInAppUri(null), isFalse);
    });

    test(
      'FcmService.isTrustedNotificationImageUrl allows HTTPS and rejects HTTP',
      () {
        expect(
          FcmService.isTrustedNotificationImageUrl(
            'https://cdn.example.com/img/notif.jpg',
          ),
          isTrue,
        );
        expect(
          FcmService.isTrustedNotificationImageUrl(
            'http://cdn.example.com/img/notif.jpg',
          ),
          isFalse,
        );
        expect(
          FcmService.isTrustedNotificationImageUrl('file:///etc/passwd'),
          isFalse,
        );
        expect(FcmService.isTrustedNotificationImageUrl(''), isFalse);
      },
    );

    test('ApiConfig uses env config with no hardcoded IPv4 fallback', () {
      dotenv.clean();
      expect(ApiConfig.baseUrl, isEmpty);
      expect(ApiConfig.appToken, isEmpty);
      expect(ApiConfig.privacyPolicyUrl, isEmpty);

      dotenv.testLoad(
        fileInput:
            'API_BASE_URL=https://api.example.com/api/v1/\nAPP_TOKEN=test-token-123\n',
      );
      expect(ApiConfig.baseUrl, 'https://api.example.com/api/v1');
      expect(ApiConfig.appToken, 'test-token-123');
      expect(ApiConfig.privacyPolicyUrl, 'https://api.example.com/privacy');
    });
  });

  group('Mobile SOLID Refactors', () {
    testWidgets(
      'RoleSwitchCard dynamically renders cards for every available role (OCP)',
      (tester) async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = StorageService(prefs);
        await storage.saveRoleMetadata(
          availableRoles: const ['USER', 'STORE', 'CAPTAIN'],
          store: const StoreSummary(
            id: 7,
            name: 'ماركت النور',
            category: 'SUPERMARKET',
          ),
          updateStore: true,
        );
        getIt.registerSingleton<StorageService>(storage);

        await tester.pumpWidget(
          const MaterialApp(
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: Scaffold(
                body: RoleSwitchCard(currentApiRole: 'USER'),
              ),
            ),
          ),
        );

        expect(find.text('التبديل إلى حساب المتجر'), findsOneWidget);
        expect(find.text('التبديل إلى وضع الكابتن'), findsOneWidget);
      },
    );

    test(
      'OffersCacheStore and OffersCubit filter expired offers and persist fresh ones',
      () async {
        SharedPreferences.setMockInitialValues({});
        final prefs = await SharedPreferences.getInstance();
        final storage = StorageService(prefs);
        final store = OffersCacheStore(storage);

        final now = DateTime.utc(2026, 12, 12, 12, 0);
        final activeOffer = CatalogProduct(
          id: 1,
          category: 'SUPERMARKET',
          name: 'شاي أخضر',
          imgUrl: 'https://cdn.example.com/tea.webp',
          price: '50',
          offerPrice: '35',
          offerExpiresAt: now.add(const Duration(hours: 6)),
          isOfferActive: true,
        );
        final expiredOffer = CatalogProduct(
          id: 2,
          category: 'SUPERMARKET',
          name: 'عرض منتهي',
          imgUrl: 'https://cdn.example.com/old.webp',
          price: '40',
          offerPrice: '20',
          offerExpiresAt: now.subtract(const Duration(hours: 1)),
          isOfferActive: true,
        );

        await store.saveOffers([activeOffer, expiredOffer]);
        final hydrated = store.readActiveOffers(now: now);
        expect(hydrated.length, 1);
        expect(hydrated.first.id, 1);

        final repo = _FakeProductsRepository(Success([activeOffer]));
        final cubit = OffersCubit(
          repository: repo,
          cacheStore: store,
          shuffleOnLoad: false,
        );
        addTearDown(cubit.close);

        await cubit.reload();
        expect(cubit.state.isLoading, isFalse);
        expect(cubit.state.offers.map((e) => e.id), [1]);
        expect(cubit.state.errorMessage, isNull);
      },
    );

    test('StoreAccountCubit delegates profile refresh to StoreRepository', () async {
      SharedPreferences.setMockInitialValues({});
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      const updatedStore = StoreSummary(
        id: 12,
        name: 'مطعم السعادة',
        category: 'RESTAURANT',
        openTime: '09:00',
        closeTime: '23:00',
      );
      final repo = _FakeStoreRepository(const Success(updatedStore));
      final cubit = StoreAccountCubit(repo, storage);
      addTearDown(cubit.close);

      await cubit.refreshProfile();
      expect(cubit.state.loading, isFalse);
      expect(cubit.state.error, isNull);
      expect(cubit.state.store, updatedStore);
      expect(storage.getStoreSummary()?.name, 'مطعم السعادة');
    });
  });
}
