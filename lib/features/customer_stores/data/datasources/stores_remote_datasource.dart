import 'package:injectable/injectable.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_endpoints.dart';
import '../models/shop_store_model.dart';

abstract class StoresRemoteDataSource {
  Future<List<ShopStoreModel>> getStores();
}

@LazySingleton(as: StoresRemoteDataSource)
class StoresRemoteDataSourceImpl implements StoresRemoteDataSource {
  final ApiClient _apiClient;
  StoresRemoteDataSourceImpl(this._apiClient);

  @override
  Future<List<ShopStoreModel>> getStores() async {
    // Errors propagate to StoresRepositoryImpl as a Failure; ShopStoresCubit
    // treats that as "no store names" and every screen falls back to the
    // legacy category-as-place behavior instead of blocking the shop.
    final endpoint = _apiClient.userRole == 'driver'
        ? ApiEndpoints.captainStores
        : ApiEndpoints.clientStores;
    final response = await _apiClient.dio.get(endpoint);
    final list = response.data['data'] as List;
    return list
        .map((e) => ShopStoreModel.fromJson(e as Map<String, dynamic>))
        .toList();
  }
}
