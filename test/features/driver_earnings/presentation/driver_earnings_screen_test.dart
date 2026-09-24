import 'dart:async';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/cache/cache_store.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/widgets/network_state_view.dart';
import 'package:tawseel/features/driver_earnings/domain/entities/captain_stats_entity.dart';
import 'package:tawseel/features/driver_earnings/domain/usecases/get_captain_stats_usecase.dart';
import 'package:tawseel/features/driver_earnings/presentation/cubit/driver_stats_cubit.dart';
import 'package:tawseel/features/driver_earnings/presentation/views/driver_earnings_screen.dart';

class MockGetCaptainStatsUseCase extends Mock
    implements GetCaptainStatsUseCase {}

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets('earnings stay visible during native refresh on $platform', (
      tester,
    ) async {
      final useCase = MockGetCaptainStatsUseCase();
      SharedPreferences.setMockInitialValues({});
      final cache = CacheStore(await SharedPreferences.getInstance());
      final connectivity = ConnectivityCubit(
        initial: ConnectivityResult.wifi,
        stream: const Stream.empty(),
      );
      final cubit = DriverStatsCubit(useCase, cache, connectivity);
      addTearDown(cubit.close);
      addTearDown(connectivity.close);
      when(() => useCase.call()).thenAnswer(
        (_) async => const Success([
          CaptainStatsPeriod(
            period: 'today',
            totalOrders: 1,
            totalDeliveryCost: 10,
          ),
        ]),
      );
      await cubit.loadStats();

      final request = Completer<Result<List<CaptainStatsPeriod>>>();
      when(() => useCase.call()).thenAnswer((_) => request.future);
      await tester.pumpWidget(
        MaterialApp(
          theme: ThemeData(platform: platform),
          home: BlocProvider.value(
            value: cubit,
            child: const Scaffold(body: DriverEarningsScreen()),
          ),
        ),
      );

      expect(find.byType(Scrollable), findsOneWidget);
      expect(
        find.byType(CupertinoSliverRefreshControl, skipOffstage: false),
        findsOneWidget,
      );
      expect(find.text('10 ج.م'), findsOneWidget);
      final scrollState = tester.state<ScrollableState>(
        find.byType(Scrollable),
      );

      await tester.drag(find.byType(CustomScrollView), const Offset(0, 350));
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));

      verify(() => useCase.call()).called(2);
      expect(find.text('10 ج.م'), findsOneWidget);
      expect(find.byType(NetworkStateView), findsNothing);
      expect(
        tester.state<ScrollableState>(find.byType(Scrollable)),
        same(scrollState),
      );

      request.complete(
        const Success([
          CaptainStatsPeriod(
            period: 'today',
            totalOrders: 2,
            totalDeliveryCost: 25,
          ),
        ]),
      );
      await tester.pumpAndSettle();

      expect(find.text('25 ج.م'), findsOneWidget);
      expect(find.text('10 ج.م'), findsNothing);
      expect(
        tester.state<ScrollableState>(find.byType(Scrollable)),
        same(scrollState),
      );
      expect(tester.takeException(), isNull);
    });
  }
}
