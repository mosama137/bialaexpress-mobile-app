import 'package:injectable/injectable.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../domain/entities/captain_stats_entity.dart';
import '../models/captain_stats_model.dart';

abstract class CaptainStatsRemoteDataSource {
  Future<List<CaptainStatsPeriod>> getStats();
}

@LazySingleton(as: CaptainStatsRemoteDataSource)
class CaptainStatsRemoteDataSourceImpl implements CaptainStatsRemoteDataSource {
  final ApiClient _apiClient;
  CaptainStatsRemoteDataSourceImpl(this._apiClient);

  @override
  Future<List<CaptainStatsPeriod>> getStats() async {
    final response = await _apiClient.dio.get(ApiEndpoints.captainStats);
    final data = response.data['data'];
    if (data is! Map<String, dynamic>) return const [];
    return CaptainStatsModel.listFromJson(data);
  }
}
