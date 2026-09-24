import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/cache_store.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/features/driver_earnings/data/repositories/captain_stats_repository_impl.dart';
import 'package:tawseel/features/driver_earnings/domain/entities/captain_stats_entity.dart';
import 'package:tawseel/features/driver_earnings/domain/usecases/get_captain_stats_usecase.dart';
import 'package:tawseel/features/driver_earnings/presentation/cubit/driver_stats_cubit.dart';
import 'package:tawseel/features/driver_earnings/presentation/cubit/driver_stats_state.dart';

class MockGetCaptainStatsUseCase extends Mock
    implements GetCaptainStatsUseCase {}

const _period = CaptainStatsPeriod(
  period: 'today',
  totalOrders: 1,
  totalDeliveryCost: 10,
);
const _updatedPeriod = CaptainStatsPeriod(
  period: 'today',
  totalOrders: 2,
  totalDeliveryCost: 25,
);

void main() {
  late MockGetCaptainStatsUseCase useCase;
  late CacheStore cache;
  late ConnectivityCubit connectivity;

  setUp(() async {
    useCase = MockGetCaptainStatsUseCase();
    SharedPreferences.setMockInitialValues({});
    cache = CacheStore(await SharedPreferences.getInstance());
  });

  blocTest<DriverStatsCubit, DriverStatsState>(
    'loadStats while offline with a warm cache sets cachedAt',
    setUp: () async {
      connectivity = ConnectivityCubit(
        initial: ConnectivityResult.none,
        stream: const Stream.empty(),
      );
      await cache.save(CaptainStatsRepositoryImpl.statsCacheKey, {});
      when(
        () => useCase.call(),
      ).thenAnswer((_) async => const Success([_period]));
    },
    build: () => DriverStatsCubit(useCase, cache, connectivity),
    act: (cubit) => cubit.loadStats(),
    expect: () => [
      isA<DriverStatsLoading>(),
      isA<DriverStatsLoaded>().having((s) => s.cachedAt, 'cachedAt', isNotNull),
    ],
    tearDown: () => connectivity.close(),
  );

  blocTest<DriverStatsCubit, DriverStatsState>(
    'loadStats while online sets cachedAt to null',
    setUp: () {
      connectivity = ConnectivityCubit(
        initial: ConnectivityResult.wifi,
        stream: const Stream.empty(),
      );
      when(
        () => useCase.call(),
      ).thenAnswer((_) async => const Success([_period]));
    },
    build: () => DriverStatsCubit(useCase, cache, connectivity),
    act: (cubit) => cubit.loadStats(),
    expect: () => [
      isA<DriverStatsLoading>(),
      isA<DriverStatsLoaded>().having((s) => s.cachedAt, 'cachedAt', isNull),
    ],
    tearDown: () => connectivity.close(),
  );

  for (final result in <Result<List<CaptainStatsPeriod>>>[
    const Success([_updatedPeriod]),
    const Failure('تعذر تحميل الإجمالي'),
  ]) {
    final cachedAt = DateTime(2026, 9, 1);
    final loaded = DriverStatsLoaded(const [_period], cachedAt: cachedAt);
    late Completer<Result<List<CaptainStatsPeriod>>> request;

    blocTest<DriverStatsCubit, DriverStatsState>(
      'refresh retains loaded content and awaits ${result.runtimeType}',
      setUp: () {
        connectivity = ConnectivityCubit(
          initial: ConnectivityResult.wifi,
          stream: const Stream.empty(),
        );
        request = Completer<Result<List<CaptainStatsPeriod>>>();
        when(() => useCase.call()).thenAnswer((_) => request.future);
      },
      build: () => DriverStatsCubit(useCase, cache, connectivity),
      seed: () => loaded,
      act: (cubit) async {
        var completed = false;
        final refresh = cubit
            .loadStats(refresh: true)
            .then((_) => completed = true);
        await Future<void>.value();

        expect(cubit.state, same(loaded));
        expect(completed, isFalse);
        verify(() => useCase.call()).called(1);

        request.complete(result);
        await refresh;
        expect(completed, isTrue);
      },
      expect: () => [
        switch (result) {
          Success(data: final stats) => DriverStatsLoaded(stats),
          Failure(message: final message) => DriverStatsError(message),
        },
      ],
      tearDown: () => connectivity.close(),
    );
  }

  for (final refresh in [false, true]) {
    blocTest<DriverStatsCubit, DriverStatsState>(
      'retry from error emits loading (refresh: $refresh)',
      setUp: () {
        connectivity = ConnectivityCubit(
          initial: ConnectivityResult.wifi,
          stream: const Stream.empty(),
        );
        when(
          () => useCase.call(),
        ).thenAnswer((_) async => const Success([_period]));
      },
      build: () => DriverStatsCubit(useCase, cache, connectivity),
      seed: () => const DriverStatsError('تعذر تحميل الإجمالي'),
      act: (cubit) => cubit.loadStats(refresh: refresh),
      expect: () => [
        const DriverStatsLoading(),
        const DriverStatsLoaded([_period]),
      ],
      tearDown: () => connectivity.close(),
    );
  }

  blocTest<DriverStatsCubit, DriverStatsState>(
    'normal reload replaces loaded content with loading',
    setUp: () {
      connectivity = ConnectivityCubit(
        initial: ConnectivityResult.wifi,
        stream: const Stream.empty(),
      );
      when(
        () => useCase.call(),
      ).thenAnswer((_) async => const Success([_updatedPeriod]));
    },
    build: () => DriverStatsCubit(useCase, cache, connectivity),
    seed: () => const DriverStatsLoaded([_period]),
    act: (cubit) => cubit.loadStats(),
    expect: () => [
      const DriverStatsLoading(),
      const DriverStatsLoaded([_updatedPeriod]),
    ],
    tearDown: () => connectivity.close(),
  );

  blocTest<DriverStatsCubit, DriverStatsState>(
    'initial refresh still emits loading and reports failure',
    setUp: () {
      connectivity = ConnectivityCubit(
        initial: ConnectivityResult.wifi,
        stream: const Stream.empty(),
      );
      when(
        () => useCase.call(),
      ).thenAnswer((_) async => const Failure('تعذر تحميل الإجمالي'));
    },
    build: () => DriverStatsCubit(useCase, cache, connectivity),
    act: (cubit) => cubit.loadStats(refresh: true),
    expect: () => [
      const DriverStatsLoading(),
      const DriverStatsError('تعذر تحميل الإجمالي'),
    ],
    tearDown: () => connectivity.close(),
  );
}
