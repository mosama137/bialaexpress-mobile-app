import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_endpoints.dart';
import '../models/catalog_product_model.dart';

class ProductsFetchResult {
  final bool isNotModified;
  final String? cacheId;
  final List<CatalogProductModel> products;

  const ProductsFetchResult({
    this.isNotModified = false,
    this.cacheId,
    this.products = const [],
  });
}

abstract class ProductsRemoteDataSource {
  Future<ProductsFetchResult> getProducts(
    String category, {
    int? storeId,
    String? cacheId,
  });

  Future<List<CatalogProductModel>> getOffers();
}

@LazySingleton(as: ProductsRemoteDataSource)
class ProductsRemoteDataSourceImpl implements ProductsRemoteDataSource {
  final ApiClient _apiClient;

  ProductsRemoteDataSourceImpl(this._apiClient);

  @override
  Future<List<CatalogProductModel>> getOffers() async {
    final response = await _apiClient.dio.get(ApiEndpoints.clientProductOffers);
    final data = response.data;
    final rawList = data is Map ? data['data'] : null;
    final list = rawList is List ? rawList : const [];
    return list
        .map(
          (item) => CatalogProductModel.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList();
  }

  @override
  Future<ProductsFetchResult> getProducts(
    String category, {
    int? storeId,
    String? cacheId,
  }) async {
    final query = <String, dynamic>{'category': category};
    if (storeId != null) query['storeId'] = storeId;
    if (cacheId != null && cacheId.isNotEmpty) query['cacheId'] = cacheId;

    final options = Options(
      headers: cacheId != null && cacheId.isNotEmpty ? {'If-None-Match': cacheId} : null,
      validateStatus: (status) => status != null && ((status >= 200 && status < 300) || status == 304),
    );

    final response = await _apiClient.dio.get(
      ApiEndpoints.clientProducts,
      queryParameters: query,
      options: options,
    );

    if (response.statusCode == 304) {
      return ProductsFetchResult(isNotModified: true, cacheId: cacheId);
    }

    final data = response.data;
    if (data is Map && data['notModified'] == true) {
      return ProductsFetchResult(isNotModified: true, cacheId: cacheId);
    }

    final resCacheId = response.headers.value('etag') ?? (data is Map ? data['cacheId'] as String? : null);
    final rawList = data is Map ? data['data'] : null;
    final list = rawList is List ? rawList : const [];

    final products = list
        .map(
          (item) => CatalogProductModel.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList();

    return ProductsFetchResult(
      isNotModified: false,
      cacheId: resCacheId,
      products: products,
    );
  }
}
