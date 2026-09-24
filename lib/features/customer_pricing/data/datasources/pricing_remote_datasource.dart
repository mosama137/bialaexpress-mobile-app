import 'package:injectable/injectable.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_endpoints.dart';
import '../models/client_pricing_model.dart';

abstract class PricingRemoteDataSource {
  Future<ClientPricingModel> getPricing();
}

@LazySingleton(as: PricingRemoteDataSource)
class PricingRemoteDataSourceImpl implements PricingRemoteDataSource {
  final ApiClient _apiClient;
  PricingRemoteDataSourceImpl(this._apiClient);

  @override
  Future<ClientPricingModel> getPricing() async {
    final response = await _apiClient.dio.get(ApiEndpoints.clientPricing);
    return ClientPricingModel.fromJson(response.data['data'] as Map<String, dynamic>);
  }
}
