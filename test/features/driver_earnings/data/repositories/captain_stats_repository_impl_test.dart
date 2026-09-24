import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/cache_store.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/features/driver_earnings/data/datasources/captain_stats_remote_datasource.dart';
import 'package:tawseel/features/driver_earnings/data/repositories/captain_stats_repository_impl.dart';
import 'package:tawseel/features/driver_earnings/domain/entities/captain_stats_entity.dart';

class MockCaptainStatsRemoteDataSource extends Mock implements CaptainStatsRemoteDataSource {}

const _period = CaptainStatsPeriod(period: 'today', totalOrders: 3, totalDeliveryCost: 45);

void main() {
  late MockCaptainStatsRemoteDataSource remote;
  late CacheStore cache;
  late CaptainStatsRepositoryImpl repository;

  setUp(() async {
    remote = MockCaptainStatsRemoteDataSource();
    SharedPreferences.setMockInitialValues({});
    cache = CacheStore(await SharedPreferences.getInstance());
  });

  test('success writes to cache and returns fresh data', () async {
    when(() => remote.getStats()).thenAnswer((_) async => [_period]);
    final connectivity = ConnectivityCubit(initial: ConnectivityResult.wifi, stream: const Stream.empty());
    repository = CaptainStatsRepositoryImpl(remote, cache, connectivity);

    final result = await repository.getStats();

    expect(result, isA<Success<List<CaptainStatsPeriod>>>());
    expect(await cache.cachedAt(CaptainStatsRepositoryImpl.statsCacheKey), isNotNull);
    connectivity.close();
  });

  test('failure while offline with a warm cache returns the cached Success', () async {
    await cache.save(CaptainStatsRepositoryImpl.statsCacheKey, {
      'stats': [_period.toJson()],
    });
    when(() => remote.getStats()).thenThrow(
      DioException(requestOptions: RequestOptions(path: '/x'), type: DioExceptionType.connectionError),
    );
    final connectivity = ConnectivityCubit(initial: ConnectivityResult.none, stream: const Stream.empty());
    repository = CaptainStatsRepositoryImpl(remote, cache, connectivity);

    final result = await repository.getStats();

    expect(result, isA<Success<List<CaptainStatsPeriod>>>());
    expect((result as Success).data.single.totalOrders, 3);
    connectivity.close();
  });

  test('failure while online returns Failure, does not read cache', () async {
    when(() => remote.getStats()).thenThrow(
      DioException(requestOptions: RequestOptions(path: '/x'), type: DioExceptionType.badResponse),
    );
    final connectivity = ConnectivityCubit(initial: ConnectivityResult.wifi, stream: const Stream.empty());
    repository = CaptainStatsRepositoryImpl(remote, cache, connectivity);

    final result = await repository.getStats();

    expect(result, isA<Failure<List<CaptainStatsPeriod>>>());
    connectivity.close();
  });
}
