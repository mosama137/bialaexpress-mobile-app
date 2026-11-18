import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/features/customer_products/domain/entities/catalog_product.dart';
import 'package:tawseel/features/customer_products/domain/repositories/products_repository.dart';
import 'package:tawseel/features/customer_products/domain/usecases/get_products_usecase.dart';
import 'package:tawseel/features/customer_products/presentation/cubit/product_catalog_cubit.dart';
import 'package:tawseel/features/customer_products/presentation/cubit/product_catalog_state.dart';

class _MockStorageService extends Mock implements StorageService {}

class _FakeProductsRepository implements ProductsRepository {
  _FakeProductsRepository(this.result);

  final Result<CatalogProductBatch> result;
  final List<String> requestedCategories = [];
  final List<String?> requestedCacheIds = [];

  @override
  Future<Result<CatalogProductBatch>> getProducts(
    String category, {
    int? storeId,
    String? cacheId,
  }) async {
    requestedCategories.add(category);
    requestedCacheIds.add(cacheId);
    return result;
  }

  @override
  Future<Result<List<CatalogProduct>>> getOffers() async => const Success([]);
}

const _cachedProduct = CatalogProduct(
  id: 1,
  category: 'SUPERMARKET',
  name: 'أرز',
  imgUrl: 'https://example.test/rice.webp',
);

const _freshProduct = CatalogProduct(
  id: 2,
  category: 'SUPERMARKET',
  name: 'لبن',
  imgUrl: 'https://example.test/milk.webp',
);

String _cachedCatalog(
  DateTime fetchedAt,
  CatalogProduct product, {
  String? cacheId,
  int? storeId,
}) =>
    jsonEncode({
      'version': 2,
      'cacheId': cacheId ?? 'test-cache-id',
      'storeId': storeId,
      'fetchedAt': fetchedAt.toIso8601String(),
      'items': [
        {
          'id': product.id,
          'category': product.category,
          'name': product.name,
          'imgUrl': product.imgUrl,
        },
      ],
    });

void main() {
  late _MockStorageService storage;

  setUp(() {
    storage = _MockStorageService();
    when(
      () => storage.saveProductCatalogJson(any(), any(), any()),
    ).thenAnswer((_) async {});
  });

  test('shows cached products immediately and retains them if server returns not modified', () async {
    when(
      () => storage.getProductCatalogJson('SUPERMARKET', any()),
    ).thenReturn(
      _cachedCatalog(
        DateTime.now().subtract(const Duration(hours: 2)),
        _cachedProduct,
        cacheId: 'cache-v1',
      ),
    );
    final repository = _FakeProductsRepository(
      const Success<CatalogProductBatch>(
        CatalogProductBatch(isNotModified: true, cacheId: 'cache-v1'),
      ),
    );
    final cubit = ProductCatalogCubit(
      GetProductsUseCase(repository),
      storage,
    );
    addTearDown(cubit.close);

    await cubit.load('SUPERMARKET');

    expect(cubit.state.status, ProductCatalogStatus.loaded);
    expect(cubit.state.products.single.name, 'أرز');
    expect(cubit.state.isRefreshing, isFalse);
    expect(repository.requestedCategories, ['SUPERMARKET']);
    expect(repository.requestedCacheIds, ['cache-v1']);
    verifyNever(() => storage.saveProductCatalogJson(any(), any(), any()));
  });

  test('refreshes a stale cache and saves the server result', () async {
    when(
      () => storage.getProductCatalogJson('SUPERMARKET', any()),
    ).thenReturn(
      _cachedCatalog(
        DateTime.now().subtract(const Duration(hours: 25)),
        _cachedProduct,
        cacheId: 'old-cache-id',
      ),
    );
    final repository = _FakeProductsRepository(
      const Success<CatalogProductBatch>(
        CatalogProductBatch(cacheId: 'new-cache-id', products: [_freshProduct]),
      ),
    );
    final cubit = ProductCatalogCubit(
      GetProductsUseCase(repository),
      storage,
    );
    addTearDown(cubit.close);

    await cubit.load('SUPERMARKET');

    expect(repository.requestedCategories, ['SUPERMARKET']);
    expect(repository.requestedCacheIds, ['old-cache-id']);
    expect(cubit.state.status, ProductCatalogStatus.loaded);
    expect(cubit.state.products.single.name, 'لبن');
    expect(cubit.state.isRefreshing, isFalse);
    verify(() => storage.saveProductCatalogJson('SUPERMARKET', any(), any())).called(1);
  });

  test('keeps a stale cache visible when the refresh fails', () async {
    when(
      () => storage.getProductCatalogJson('SUPERMARKET', any()),
    ).thenReturn(
      _cachedCatalog(
        DateTime.now().subtract(const Duration(hours: 25)),
        _cachedProduct,
      ),
    );
    final repository = _FakeProductsRepository(
      const Failure<CatalogProductBatch>('تحقق من اتصال الإنترنت'),
    );
    final cubit = ProductCatalogCubit(
      GetProductsUseCase(repository),
      storage,
    );
    addTearDown(cubit.close);

    await cubit.load('SUPERMARKET');

    expect(cubit.state.status, ProductCatalogStatus.loaded);
    expect(cubit.state.products.single.name, 'أرز');
    expect(cubit.state.errorMessage, 'تحقق من اتصال الإنترنت');
    verifyNever(() => storage.saveProductCatalogJson(any(), any(), any()));
  });
}
