import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_endpoints.dart';
import '../models/catalog_product_model.dart';

abstract class ProductsRemoteDataSource {
  Future<List<CatalogProductModel>> getProducts(String category, {int? storeId});
}

class ProductsRemoteDataSourceImpl implements ProductsRemoteDataSource {
  final ApiClient _apiClient;

  ProductsRemoteDataSourceImpl(this._apiClient);

  @override
  Future<List<CatalogProductModel>> getProducts(String category, {int? storeId}) async {
    final query = <String, dynamic>{'category': category};
    if (storeId != null) query['storeId'] = storeId;
    final response = await _apiClient.dio.get(
      ApiEndpoints.clientProducts,
      queryParameters: query,
    );
    final list = response.data['data'] as List;
    return list
        .map(
          (item) => CatalogProductModel.fromJson(
            Map<String, dynamic>.from(item as Map),
          ),
        )
        .toList();
  }
}
