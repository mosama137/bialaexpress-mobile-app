import 'package:injectable/injectable.dart';
import '../../../../core/cache/cache_store.dart';
import '../../../../core/network/connectivity_cubit.dart';
import '../../../../core/network/map_dio_error.dart';
import '../../../../core/network/result.dart';
import '../../domain/entities/captain_stats_entity.dart';
import '../../domain/repositories/captain_stats_repository.dart';
import '../datasources/captain_stats_remote_datasource.dart';

@LazySingleton(as: CaptainStatsRepository)
class CaptainStatsRepositoryImpl implements CaptainStatsRepository {
  final CaptainStatsRemoteDataSource _remote;
  final CacheStore _cache;
  final ConnectivityCubit _connectivity;
  CaptainStatsRepositoryImpl(this._remote, this._cache, this._connectivity);

  static const statsCacheKey = 'captain_stats';

  @override
  Future<Result<List<CaptainStatsPeriod>>> getStats() async {
    try {
      final stats = await _remote.getStats();
      await _cache.save(statsCacheKey, {'stats': stats.map((s) => s.toJson()).toList()});
      return Success(stats);
    } catch (e) {
      if (_connectivity.isOffline) {
        final cached = await _cache.read(statsCacheKey, (json) => json);
        if (cached != null) {
          final stats = (cached.value['stats'] as List)
              .cast<Map<String, dynamic>>()
              .map(CaptainStatsPeriod.fromJson)
              .toList();
          return Success(stats);
        }
      }
      return Failure(mapDioError(e));
    }
  }
}
