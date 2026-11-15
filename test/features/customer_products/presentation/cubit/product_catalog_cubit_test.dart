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

  final Result<List<CatalogProduct>> result;
  final List<String> requestedCategories = [];

  @override
  Future<Result<List<CatalogProduct>>> getProducts(
    String category, {
    int? storeId,
  }) async {
    requestedCategories.add(category);
    return result;
  }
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

String _cachedCatalog(DateTime fetchedAt, CatalogProduct product) => jsonEncode({
  'version': 1,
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
      () => storage.saveProductCatalogJson(any(), any()),
    ).thenAnswer((_) async {});
  });

  test('loads a fresh local cache without calling the API', () async {
    when(
      () => storage.getProductCatalogJson('SUPERMARKET'),
    ).thenReturn(
      _cachedCatalog(
        DateTime.now().subtract(const Duration(hours: 2)),
        _cachedProduct,
      ),
    );
    final repository = _FakeProductsRepository(
      const Success<List<CatalogProduct>>([]),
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
    expect(repository.requestedCategories, isEmpty);
  });

  test('refreshes a stale cache and saves the server result', () async {
    when(
      () => storage.getProductCatalogJson('SUPERMARKET'),
    ).thenReturn(
      _cachedCatalog(
        DateTime.now().subtract(const Duration(hours: 25)),
        _cachedProduct,
      ),
    );
    final repository = _FakeProductsRepository(
      const Success<List<CatalogProduct>>([_freshProduct]),
    );
    final cubit = ProductCatalogCubit(
      GetProductsUseCase(repository),
      storage,
    );
    addTearDown(cubit.close);

    await cubit.load('SUPERMARKET');

    expect(repository.requestedCategories, ['SUPERMARKET']);
    expect(cubit.state.status, ProductCatalogStatus.loaded);
    expect(cubit.state.products.single.name, 'لبن');
    expect(cubit.state.isRefreshing, isFalse);
    verify(() => storage.saveProductCatalogJson('SUPERMARKET', any())).called(1);
  });

  test('keeps a stale cache visible when the refresh fails', () async {
    when(
      () => storage.getProductCatalogJson('SUPERMARKET'),
    ).thenReturn(
      _cachedCatalog(
        DateTime.now().subtract(const Duration(hours: 25)),
        _cachedProduct,
      ),
    );
    final repository = _FakeProductsRepository(
      const Failure<List<CatalogProduct>>('تحقق من اتصال الإنترنت'),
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
    verifyNever(() => storage.saveProductCatalogJson(any(), any()));
  });
}
