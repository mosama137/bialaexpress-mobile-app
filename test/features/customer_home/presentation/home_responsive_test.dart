import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/services/coverage_controller.dart';
import 'package:tawseel/core/widgets/app_content.dart';
import 'package:tawseel/features/customer_history/domain/entities/history_order.dart';
import 'package:tawseel/features/customer_home/domain/entities/ad.dart';
import 'package:tawseel/features/customer_home/presentation/cubit/ads_cubit.dart';
import 'package:tawseel/features/customer_home/presentation/cubit/home_cubit.dart';
import 'package:tawseel/features/customer_home/presentation/cubit/home_state.dart';
import 'package:tawseel/features/customer_home/presentation/views/home_screen.dart';
import 'package:tawseel/features/customer_home/presentation/views/home_kiosk_screen.dart';
import 'package:tawseel/features/customer_home/presentation/views/home_shipping_screen.dart';

class _HomeCubit extends MockCubit<HomeState> implements HomeCubit {}

class _AdsCubit extends MockCubit<List<Ad>> implements AdsCubit {}

class _Coverage extends Mock implements CoverageController {}

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'tour_completed_home_screen_tour': true,
    });
    getIt.registerSingleton<AppTourService>(
      AppTourService(await SharedPreferences.getInstance()),
    );
    final coverage = _Coverage();
    when(() => coverage.isCustomer).thenReturn(false);
    getIt.registerSingleton<CoverageController>(coverage);
  });
  tearDown(() => getIt.reset());

  testWidgets('home tour preparation scrolls in a short large-text viewport', (
    tester,
  ) async {
    await getIt<AppTourService>().reset('home_screen_tour');
    final home = _HomeCubit();
    final ads = _AdsCubit();
    whenListen(
      home,
      const Stream<HomeState>.empty(),
      initialState: const HomeLoaded([]),
    );
    whenListen(ads, const Stream<List<Ad>>.empty(), initialState: <Ad>[]);
    when(() => home.loadRecentActivities()).thenAnswer((_) async {});
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 320,
              height: 120,
              child: MediaQuery(
                data: const MediaQueryData(textScaler: TextScaler.linear(2)),
                child: MultiBlocProvider(
                  providers: [
                    BlocProvider<HomeCubit>.value(value: home),
                    BlocProvider<AdsCubit>.value(value: ads),
                  ],
                  child: const HomeScreen(),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    expect(find.text('جارٍ تجهيز الإرشادات…'), findsOneWidget);
    expect(tester.takeException(), isNull);
    expect(
      tester.widget<AbsorbPointer>(find.byType(AbsorbPointer).last).absorbing,
      isTrue,
    );
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump(const Duration(seconds: 2));
    await home.close();
    await ads.close();
  });

  for (final size in [
    const Size(320, 568),
    const Size(640, 320),
    const Size(1024, 768),
  ]) {
    testWidgets('home cards, states and orphan screens fit $size at scale 2', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      Widget host(Widget child) => MaterialApp(
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(
            context,
          ).copyWith(textScaler: TextScaler.linear(2)),
          child: child!,
        ),
        home: child,
      );
      for (final state in <HomeState>[
        const HomeInitial(),
        const HomeLoaded([]),
        const HomeLoaded([
          HistoryOrder(
            orderId: '12345678901234567890',
            type: OrderType.shipping,
            status: 'حالة طلب طويلة للاختبار على شاشة صغيرة',
            date: '2026-10-05 12:34',
            totalPrice: 99999999.99,
            isActive: true,
          ),
        ]),
      ]) {
        final home = _HomeCubit();
        final ads = _AdsCubit();
        whenListen(home, const Stream<HomeState>.empty(), initialState: state);
        whenListen(ads, const Stream<List<Ad>>.empty(), initialState: <Ad>[]);
        when(() => home.loadRecentActivities()).thenAnswer((_) async {});
        await tester.pumpWidget(
          host(
            Scaffold(
              body: AppContent(
                child: MultiBlocProvider(
                  providers: [
                    BlocProvider<HomeCubit>.value(value: home),
                    BlocProvider<AdsCubit>.value(value: ads),
                  ],
                  child: const HomeScreen(),
                ),
              ),
            ),
          ),
        );
        await tester.pump(const Duration(seconds: 2));
        expect(tester.takeException(), isNull);
        await tester.drag(
          find.byType(CustomScrollView),
          const Offset(0, -1500),
        );
        await tester.pump(const Duration(seconds: 1));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
        await home.close();
        await ads.close();
      }
      for (final screen in [
        const HomeKioskScreen(),
        const HomeShippingScreen(),
      ]) {
        await tester.pumpWidget(host(screen));
        await tester.pump();
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
