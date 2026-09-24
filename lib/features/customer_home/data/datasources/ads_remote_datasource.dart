import 'package:injectable/injectable.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_endpoints.dart';
import '../models/ad_model.dart';

abstract class AdsRemoteDataSource {
  Future<List<AdModel>> getAds();
}

@LazySingleton(as: AdsRemoteDataSource)
class AdsRemoteDataSourceImpl implements AdsRemoteDataSource {
  final ApiClient _apiClient;
  AdsRemoteDataSourceImpl(this._apiClient);

  @override
  Future<List<AdModel>> getAds() async {
    // Errors (including a 403 on the ads endpoint) propagate to
    // AdsRepositoryImpl as a Failure; AdsCubit.reload() already falls back
    // to an empty list when there's no cached baseline, and otherwise keeps
    // showing the last good cached ads instead of wiping them out.
    final response = await _apiClient.dio.get(ApiEndpoints.clientAds);
    final list = response.data['data'] as List;
    return list.map((e) => AdModel.fromJson(e as Map<String, dynamic>)).toList();
  }
}
