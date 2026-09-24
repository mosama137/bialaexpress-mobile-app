import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/cache/cache_store.dart';
import '../../../../core/network/connectivity_cubit.dart';
import '../../../../core/network/result.dart';
import '../../data/repositories/captain_stats_repository_impl.dart';
import '../../domain/usecases/get_captain_stats_usecase.dart';
import 'driver_stats_state.dart';

@injectable
class DriverStatsCubit extends Cubit<DriverStatsState> {
  final GetCaptainStatsUseCase _getStats;
  final CacheStore _cache;
  final ConnectivityCubit _connectivity;
  DriverStatsCubit(this._getStats, this._cache, this._connectivity)
    : super(const DriverStatsLoading());

  Future<void> loadStats({bool refresh = false}) async {
    if (!refresh || state is! DriverStatsLoaded) {
      emit(const DriverStatsLoading());
    }
    final result = await _getStats();
    if (isClosed) return;

    switch (result) {
      case Success(data: final stats):
        // A Success while offline came from the repository's cache fallback
        // (Task 10) — surface when it was cached so the UI can flag it.
        final cachedAt = _connectivity.isOffline
            ? await _cache.cachedAt(CaptainStatsRepositoryImpl.statsCacheKey)
            : null;
        emit(DriverStatsLoaded(stats, cachedAt: cachedAt));
      case Failure(message: final message):
        emit(DriverStatsError(message));
    }
  }
}
