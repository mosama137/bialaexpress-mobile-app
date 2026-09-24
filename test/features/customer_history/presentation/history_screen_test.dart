import 'dart:async';

import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/theme/order_status_colors.dart';
import 'package:tawseel/core/tour/app_tour_controller.dart';
import 'package:tawseel/core/tour/app_tour_help_button.dart';
import 'package:tawseel/core/tour/app_tour_tooltip.dart';
import 'package:tawseel/core/widgets/app_refresh_indicator.dart';
import 'package:tawseel/core/widgets/network_state_view.dart';
import 'package:tawseel/core/widgets/shimmer.dart';
import 'package:tawseel/features/customer_history/domain/entities/history_order.dart';
import 'package:tawseel/features/customer_history/presentation/cubit/history_cubit.dart';
import 'package:tawseel/features/customer_history/presentation/cubit/history_state.dart';
import 'package:tawseel/features/customer_history/presentation/views/history_screen.dart';

class MockHistoryCubit extends MockCubit<HistoryState>
    implements HistoryCubit {}

final _order = HistoryOrder(
  orderId: '1',
  formattedOrderId: '#SHP-1',
  type: OrderType.shipping,
  status: kOrderStatusLabels[3],
  date: '2026-09-01',
  totalPrice: 10,
  isActive: false,
);

void main() {
  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'tour_completed_history_screen_tour': true,
    });
    getIt.registerSingleton<AppTourService>(
      AppTourService(await SharedPreferences.getInstance()),
    );
  });

  tearDown(() => getIt.reset());

  testWidgets('replaying scrolled history remounts the first order', (
    tester,
  ) async {
    final cubit = MockHistoryCubit();
    final registry = AppTourRegistry();
    addTearDown(cubit.close);
    addTearDown(registry.dispose);
    whenListen(
      cubit,
      const Stream<HistoryState>.empty(),
      initialState: HistorySuccess(List.filled(30, _order)),
    );
    when(() => cubit.loadMore()).thenAnswer((_) async {});
    await tester.pumpWidget(
      MaterialApp(
        home: AppTourScope(
          registry: registry,
          isCurrent: () => true,
          child: Scaffold(
            appBar: AppBar(
              leading: ListenableBuilder(
                listenable: registry,
                builder: (_, _) => AppTourHelpButton(
                  controller: registry['history_screen_tour'],
                ),
              ),
            ),
            body: BlocProvider<HistoryCubit>.value(
              value: cubit,
              child: const HistoryScreen(),
            ),
          ),
        ),
      ),
    );
    await tester.pump(const Duration(seconds: 2));
    await tester.pump();
    final controller = tester
        .widget<AppRefreshIndicator>(find.byType(AppRefreshIndicator))
        .controller!;
    controller.jumpTo(controller.position.maxScrollExtent);
    await tester.pumpAndSettle();
    expect(controller.offset, greaterThan(0));
    await tester.tap(find.byType(AppTourHelpButton));
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    expect(find.byType(AppTourTooltip), findsOneWidget);
    expect(controller.offset, closeTo(0, 0.1));
    await tester.tap(find.text('التالي'));
    for (var i = 0; i < 25; i++) {
      await tester.pump(const Duration(milliseconds: 100));
    }
    final tooltip = tester.widget<AppTourTooltip>(find.byType(AppTourTooltip));
    expect(tooltip.step.title, 'تفاصيل الطلب');
    expect(tooltip.step.targetKey.currentContext, isNotNull);
    registry.cancelAll();
    await tester.pump();
    expect(tester.takeException(), isNull);
  });

  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      'history keeps refresh control across states and top overscroll never paginates on $platform',
      (tester) async {
        final cubit = MockHistoryCubit();
        final states = StreamController<HistoryState>();
        addTearDown(cubit.close);
        addTearDown(states.close);
        final loaded = HistorySuccess([_order], hasMore: true);
        whenListen(cubit, states.stream, initialState: loaded);
        when(() => cubit.loadMore()).thenAnswer((_) async {});

        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(platform: platform),
            home: BlocProvider<HistoryCubit>.value(
              value: cubit,
              child: const Scaffold(body: HistoryScreen()),
            ),
          ),
        );

        final refreshFinder = find.byType(
          CupertinoSliverRefreshControl,
          skipOffstage: false,
        );
        final scrollFinder = find.descendant(
          of: find.byType(AppRefreshIndicator),
          matching: find.byType(Scrollable),
        );
        final control = tester.state(refreshFinder);
        final scroll = tester.state<ScrollableState>(scrollFinder);
        final controller = tester
            .widget<AppRefreshIndicator>(find.byType(AppRefreshIndicator))
            .controller;
        final filter = tester.element(find.byType(ChoiceChip).first);

        expect(find.byType(AppShimmer), findsOneWidget);
        expect(find.text(_order.displayLabel), findsNothing);
        await tester.pump(const Duration(milliseconds: 1999));
        expect(find.byType(AppShimmer), findsOneWidget);
        await tester.pump(const Duration(milliseconds: 1));
        expect(find.byType(AppShimmer), findsNothing);
        expect(find.text(_order.displayLabel), findsOneWidget);

        for (final next in <HistoryState>[
          const HistorySuccess([]),
          const HistoryError('refresh failed'),
          loaded,
        ]) {
          final refresh = Completer<void>();
          when(
            () => cubit.loadHistory(refresh: true),
          ).thenAnswer((_) => refresh.future);
          // A short loaded list exposes erroneous bottom checks during top overscroll.
          expect(scroll.position.pixels, closeTo(0, 0.01));
          expect(scroll.position.maxScrollExtent, lessThanOrEqualTo(200));
          await tester.drag(
            find.byType(CustomScrollView),
            const Offset(0, 350),
          );
          expect(scroll.position.pixels, lessThan(0));
          verifyNever(() => cubit.loadMore());
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));

          verify(() => cubit.loadHistory(refresh: true)).called(1);
          verifyNever(() => cubit.loadHistory());
          verifyNever(() => cubit.loadMore());
          expect(refresh.isCompleted, isFalse);
          expect(find.byType(AppShimmer), findsNothing);

          states.add(next);
          await tester.pump();
          expect(tester.state(refreshFinder), same(control));
          expect(tester.state<ScrollableState>(scrollFinder), same(scroll));
          expect(
            tester
                .widget<AppRefreshIndicator>(find.byType(AppRefreshIndicator))
                .controller,
            same(controller),
          );
          expect(tester.element(find.byType(ChoiceChip).first), same(filter));
          expect(find.byType(AppShimmer), findsNothing);
          if (next is HistoryError) {
            expect(find.byType(NetworkStateView), findsOneWidget);
            expect(find.text(next.message), findsOneWidget);
          } else {
            expect(find.byType(NetworkStateView), findsNothing);
            expect(
              find.text(_order.displayLabel),
              next == loaded ? findsOneWidget : findsNothing,
            );
          }

          refresh.complete();
          await tester.pumpAndSettle();
          expect(tester.state(refreshFinder), same(control));
          expect(tester.takeException(), isNull);
        }
      },
    );
  }
}
