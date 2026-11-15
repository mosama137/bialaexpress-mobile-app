import 'dart:async';
import 'package:bloc_test/bloc_test.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/app.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/api_client.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/coverage_controller.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/driver_dashboard/presentation/views/driver_dashboard_screen.dart';
import 'package:tawseel/features/driver_home/data/active_order_store.dart';
import 'package:tawseel/features/driver_home/data/collected_shops_store.dart';
import 'package:tawseel/features/driver_home/data/models/captain_order_model.dart';
import 'package:tawseel/features/driver_home/domain/entities/captain_order_entity.dart';
import 'package:tawseel/features/driver_home/domain/usecases/accept_order_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/confirm_shop_collected_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/deliver_order_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/get_available_order_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/get_captain_status_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/mark_order_on_the_way_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/reject_order_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/update_status_usecase.dart';
import 'package:tawseel/features/driver_home/presentation/cubit/driver_session_cubit.dart';
import 'package:tawseel/features/driver_home/presentation/cubit/driver_session_state.dart';
import 'package:tawseel/features/driver_order_details/presentation/views/active_order_details_screen.dart';

class MockGetAvailableOrderUseCase extends Mock
    implements GetAvailableOrderUseCase {}

class MockAcceptOrderUseCase extends Mock implements AcceptOrderUseCase {}

class MockConfirmShopCollectedUseCase extends Mock
    implements ConfirmShopCollectedUseCase {}

class MockMarkOrderOnTheWayUseCase extends Mock
    implements MarkOrderOnTheWayUseCase {}

class MockRejectOrderUseCase extends Mock implements RejectOrderUseCase {}

class MockDeliverOrderUseCase extends Mock implements DeliverOrderUseCase {}

class MockUpdateStatusUseCase extends Mock implements UpdateStatusUseCase {}

class MockGetCaptainStatusUseCase extends Mock
    implements GetCaptainStatusUseCase {}

class MockSharedPreferences extends Mock implements SharedPreferences {}

class MockDriverSessionCubit extends MockCubit<DriverSessionState>
    implements DriverSessionCubit {}

class MockApiClient extends Mock implements ApiClient {}

class MockOrdersHistoryStore extends Mock implements OrdersHistoryStore {}

class MockCoverageController extends Mock implements CoverageController {}

CaptainOrderEntity order(int id, {String status = 'IN_PROGRESS'}) =>
    CaptainOrderEntity(
      id: id,
      formattedOrderId: 'TEST-$id',
      type: CaptainOrderType.shipping,
      status: status,
      deliveryCost: 10,
      receiverPhone: 'test-phone',
      receiverName: 'Receiver',
      createdAt: DateTime.utc(2026),
    );

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late MockGetAvailableOrderUseCase getAvailableOrder;
  late MockAcceptOrderUseCase acceptOrder;
  late MockRejectOrderUseCase rejectOrder;
  late MockDeliverOrderUseCase deliverOrder;
  late MockUpdateStatusUseCase updateStatus;
  late MockGetCaptainStatusUseCase getStatus;
  late SharedPreferences prefs;
  late StorageService storage;
  late ActiveOrderStore activeOrderStore;
  late StreamController<List<ConnectivityResult>> connectivityStream;
  late ConnectivityCubit connectivity;

  setUp(() async {
    getAvailableOrder = MockGetAvailableOrderUseCase();
    acceptOrder = MockAcceptOrderUseCase();
    rejectOrder = MockRejectOrderUseCase();
    deliverOrder = MockDeliverOrderUseCase();
    updateStatus = MockUpdateStatusUseCase();
    getStatus = MockGetCaptainStatusUseCase();
    SharedPreferences.setMockInitialValues({
      'user_role': 'driver',
      'user_id': 1,
    });
    prefs = await SharedPreferences.getInstance();
    storage = StorageService(prefs);
    activeOrderStore = ActiveOrderStore(prefs);
    when(
      () => getAvailableOrder.call(),
    ).thenAnswer((_) async => const Success(null));
    when(() => getStatus.call()).thenAnswer((_) async => const Success(false));
    connectivityStream = StreamController<List<ConnectivityResult>>();
    connectivity = ConnectivityCubit(
      initial: ConnectivityResult.wifi,
      stream: connectivityStream.stream,
    );
  });

  tearDown(() {
    unawaited(connectivity.close());
    unawaited(connectivityStream.close());
  });

  DriverSessionCubit buildCubit() => DriverSessionCubit(
    getAvailableOrder,
    acceptOrder,
    rejectOrder,
    deliverOrder,
    updateStatus,
    getStatus,
    activeOrderStore,
    connectivity,
    storage,
  );

  // Drain mocked startup reads and SharedPreferences writes without starting
  // another refresh (which would invalidate the response under test).
  Future<void> settleRequests() => Future<void>.delayed(Duration.zero);

  test('assignment parsing requires explicit order and accept status', () {
    for (final json in <Map<String, dynamic>>[
      {},
      {'order': []},
      {
        'order': {'id': 1},
      },
    ]) {
      expect(
        () => AvailableOrderResponseModel.fromJson(json),
        throwsFormatException,
      );
    }
    expect(AvailableOrderResponseModel.fromJson({'order': null}).order, isNull);
    expect(
      () => AcceptOrderResponseModel.fromJson({'orderId': 1}),
      throwsA(isA<TypeError>()),
    );
  });

  for (final postFails in [false, true]) {
    for (final outcome in [
      'active',
      'pending',
      'different',
      'absent',
      'timeout',
    ]) {
      test('accept POST failure=$postFails reconciles $outcome', () async {
        final offer = order(1, status: 'PENDING');
        when(
          () => getAvailableOrder.call(),
        ).thenAnswer((_) async => Success(offer));
        when(() => acceptOrder.call()).thenAnswer(
          (_) async => postFails
              ? const Failure('accept timeout')
              : const Success('IN_PROGRESS'),
        );
        final cubit = buildCubit();
        addTearDown(cubit.close);
        await settleRequests();
        final Result<CaptainOrderEntity?> confirmation = switch (outcome) {
          'active' => Success(order(1)),
          'pending' => Success(offer),
          'different' => Success(order(2, status: 'PENDING')),
          'absent' => const Success(null),
          _ => const Failure('GET timeout'),
        };
        when(
          () => getAvailableOrder.call(),
        ).thenAnswer((_) async => confirmation);

        await cubit.acceptCurrentOffer();

        expect(
          cubit.state.activeOrder,
          outcome == 'active' ? order(1) : isNull,
        );
        expect(
          activeOrderStore.read(),
          outcome == 'active' ? order(1) : isNull,
        );
        expect(cubit.state.availableOffer, switch (outcome) {
          'pending' || 'timeout' => offer,
          'different' => order(2, status: 'PENDING'),
          _ => isNull,
        });
        expect((cubit.state as DriverSessionReady).isAccepting, isFalse);
        if (outcome != 'active') {
          expect(
            (cubit.state as DriverSessionReady).snackbarMessage,
            isNotEmpty,
          );
        }
        if (outcome == 'pending' || outcome == 'timeout') {
          when(
            () => getAvailableOrder.call(),
          ).thenAnswer((_) async => Success(order(1)));
          await cubit.acceptCurrentOffer();
          expect(cubit.state.activeOrder, order(1));
          verify(() => acceptOrder.call()).called(2);
        } else {
          verify(() => acceptOrder.call()).called(1);
        }
        verifyNever(() => rejectOrder.call());
        expect(activeOrderStore.readCompleted(), isEmpty);
      });
    }
  }

  test(
    'different IN_PROGRESS assignment cannot confirm the original offer',
    () async {
      final offer = order(1, status: 'PENDING');
      when(
        () => getAvailableOrder.call(),
      ).thenAnswer((_) async => Success(offer));
      when(
        () => acceptOrder.call(),
      ).thenAnswer((_) async => const Success('IN_PROGRESS'));
      final cubit = buildCubit();
      addTearDown(cubit.close);
      await settleRequests();
      final states = <DriverSessionState>[];
      final subscription = cubit.stream.listen(states.add);
      addTearDown(subscription.cancel);
      when(
        () => getAvailableOrder.call(),
      ).thenAnswer((_) async => Success(order(2)));

      await cubit.acceptCurrentOffer();
      await settleRequests();

      expect(states.every((state) => state.activeOrder?.id != 1), isTrue);
      expect(
        states.whereType<DriverSessionReady>().any(
          (state) => state.snackbarMessage != null,
        ),
        isTrue,
      );
      expect(cubit.state.activeOrder, order(2));
      expect(activeOrderStore.read(), order(2));
      verify(() => getAvailableOrder.call()).called(3);
      verifyNever(() => rejectOrder.call());
    },
  );

  test(
    'accept fences old polls and blocks refresh until confirmation',
    () async {
      final offer = order(1, status: 'PENDING');
      when(
        () => getAvailableOrder.call(),
      ).thenAnswer((_) async => Success(offer));
      final cubit = buildCubit();
      addTearDown(cubit.close);
      await settleRequests();
      final oldRead = Completer<Result<CaptainOrderEntity?>>();
      when(() => getAvailableOrder.call()).thenAnswer((_) => oldRead.future);
      final poll = cubit.refreshAvailableOrder();
      final post = Completer<Result<String>>();
      when(() => acceptOrder.call()).thenAnswer((_) => post.future);
      final accepting = cubit.acceptCurrentOffer();
      await cubit.refreshAvailableOrder();
      await cubit.refreshNow();
      await cubit.acceptCurrentOffer();
      verify(() => getAvailableOrder.call()).called(2);
      oldRead.complete(Success(order(2)));
      await poll;
      expect(cubit.state.availableOffer, offer);
      expect(cubit.state.activeOrder, isNull);
      final confirmation = Completer<Result<CaptainOrderEntity?>>();
      when(
        () => getAvailableOrder.call(),
      ).thenAnswer((_) => confirmation.future);
      post.complete(const Success('IN_PROGRESS'));
      await settleRequests();
      expect(cubit.state.activeOrder, isNull);
      await cubit.refreshAvailableOrder();
      await cubit.refreshNow();
      confirmation.complete(Success(order(1)));
      await accepting;
      expect(cubit.state.activeOrder, order(1));
      verify(() => getAvailableOrder.call()).called(1);
      verify(() => acceptOrder.call()).called(1);
      verifyNever(() => rejectOrder.call());
    },
  );

  test(
    'cached PENDING is never restored as active, even if GET fails',
    () async {
      final pending = order(1, status: 'PENDING');
      await activeOrderStore.save(pending);
      when(
        () => getAvailableOrder.call(),
      ).thenAnswer((_) async => const Failure('timeout'));
      final cubit = buildCubit();
      addTearDown(cubit.close);
      expect(cubit.state.activeOrder, isNull);
      expect(cubit.state.availableOffer, pending);
      await settleRequests();
      expect(cubit.state.activeOrder, isNull);
      expect(cubit.state.availableOffer, pending);
    },
  );

  for (final outcome in ['active', 'pending', 'absent', 'timeout']) {
    test(
      'mutation failure reconciliation preserves or releases on $outcome read',
      () async {
        final active = order(1);
        when(
          () => getAvailableOrder.call(),
        ).thenAnswer((_) async => Success(active));
        final cubit = buildCubit();
        addTearDown(cubit.close);
        await settleRequests();
        final Result<CaptainOrderEntity?> response = switch (outcome) {
          'active' => Success(active),
          'pending' => Success(order(1, status: 'PENDING')),
          'absent' => const Success(null),
          _ => const Failure('timeout'),
        };
        when(() => getAvailableOrder.call()).thenAnswer((_) async => response);
        await cubit.reconcileActiveOrder(1);
        final retained = outcome == 'active' || outcome == 'timeout';
        expect(cubit.state.activeOrder, retained ? active : isNull);
        expect(activeOrderStore.read(), retained ? active : isNull);
        expect(
          cubit.state.availableOffer,
          outcome == 'pending' ? order(1, status: 'PENDING') : isNull,
        );
        verifyNever(() => rejectOrder.call());
        expect(activeOrderStore.readCompleted(), isEmpty);
      },
    );
  }

  for (final statusFails in [false, true]) {
    testWidgets(
      'mutation reconciliation restarts in-flight status and polling, failure=$statusFails',
      (tester) async {
        final active = order(1);
        when(
          () => getAvailableOrder.call(),
        ).thenAnswer((_) async => Success(active));
        final cubit = buildCubit();
        try {
          await tester.pump();
          expect(cubit.state.activeOrder, active);
          verify(() => getStatus.call()).called(1);
          verify(() => getAvailableOrder.call()).called(1);

          final staleStatus = Completer<Result<bool>>();
          when(() => getStatus.call()).thenAnswer((_) => staleStatus.future);
          await tester.pump(DriverSessionCubit.pollInterval);
          expect(cubit.state.availabilitySync, AvailabilitySync.checking);
          verify(() => getStatus.call()).called(1);
          verifyNever(() => getAvailableOrder.call());

          final replacementStatus = Completer<Result<bool>>();
          when(
            () => getStatus.call(),
          ).thenAnswer((_) => replacementStatus.future);
          final reconciliation = cubit.reconcileActiveOrder(1);
          await tester.pump();
          expect(cubit.state.availabilitySync, AvailabilitySync.checking);
          expect(cubit.state.activeOrder, active);
          verify(() => getStatus.call()).called(1);
          verifyNever(() => getAvailableOrder.call());

          replacementStatus.complete(
            statusFails ? const Failure('timeout') : const Success(false),
          );
          await tester.pump();
          await reconciliation;
          expect(
            cubit.state.availabilitySync,
            statusFails ? AvailabilitySync.failed : AvailabilitySync.confirmed,
          );
          expect(cubit.state.activeOrder, active);
          expect(activeOrderStore.read(), active);
          verify(() => getAvailableOrder.call()).called(1);

          final reconciledState = cubit.state;
          staleStatus.complete(const Success(true));
          await tester.pump();
          expect(cubit.state, same(reconciledState));
          verifyNever(() => getAvailableOrder.call());

          when(
            () => getStatus.call(),
          ).thenAnswer((_) async => const Success(false));
          for (var tick = 0; tick < 2; tick++) {
            await tester.pump(DriverSessionCubit.pollInterval);
            verify(() => getStatus.call()).called(1);
            verify(() => getAvailableOrder.call()).called(1);
            expect(cubit.state.availabilitySync, AvailabilitySync.confirmed);
            expect(cubit.state.activeOrder, active);
            expect(activeOrderStore.read(), active);
          }
          verifyNever(() => rejectOrder.call());
          verifyNever(() => updateStatus.call(any()));
        } finally {
          await cubit.close();
        }
      },
    );
  }

  for (final onTheWay in [false, true]) {
    testWidgets(
      'network failure preserves details and checklist, onTheWay=$onTheWay',
      (tester) async {
        final active = CaptainOrderEntity(
          id: 1,
          formattedOrderId: 'TEST-1',
          type: CaptainOrderType.shopping,
          status: 'IN_PROGRESS',
          deliveryCost: 10,
          receiverPhone: '',
          receiverName: '',
          createdAt: DateTime.utc(2026),
          shoppingDetails: const CaptainShoppingDetails(
            id: 4,
            shopCount: 1,
            shops: [
              CaptainShopDetail(
                id: 5,
                shopSequence: 1,
                shopName: 'Shop',
                items: [],
                status: 'PENDING',
              ),
            ],
          ),
        );
        final shops = CollectedShopsStore(prefs);
        if (onTheWay) await shops.toggle(1, 1, true);
        final collect = MockConfirmShopCollectedUseCase();
        final notify = MockMarkOrderOnTheWayUseCase();
        when(
          () => collect.call(5, any()),
        ).thenAnswer((_) async => const Failure('network timeout'));
        when(
          () => notify.call(),
        ).thenAnswer((_) async => const Failure('network timeout'));
        await getIt.reset();
        getIt.registerSingleton<CollectedShopsStore>(shops);
        getIt.registerSingleton<ConfirmShopCollectedUseCase>(collect);
        getIt.registerSingleton<MarkOrderOnTheWayUseCase>(notify);
        when(
          () => getAvailableOrder.call(),
        ).thenAnswer((_) async => Success(active));
        final cubit = buildCubit();
        try {
          await tester.pump();
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(splashFactory: NoSplash.splashFactory),
              home: BlocProvider.value(
                value: cubit,
                child: const ActiveOrderDetailsScreen(orderId: '1'),
              ),
            ),
          );
          when(
            () => getAvailableOrder.call(),
          ).thenAnswer((_) async => const Failure('GET timeout'));
          await tester.tap(
            find.text(onTheWay ? 'تم تجميع الطلب' : 'تم'),
          );
          await tester.pumpAndSettle();
          if (!onTheWay) {
            await tester.tap(
              find.descendant(
                of: find.byType(AlertDialog),
                matching: find.text('تم'),
              ),
            );
            await tester.pumpAndSettle();
          }
          expect(find.byType(ActiveOrderDetailsScreen), findsOneWidget);
          expect(find.text('network timeout'), findsOneWidget);
          expect(cubit.state.activeOrder, active);
          expect(activeOrderStore.read(), active);
          expect(shops.read(1), onTheWay ? {1} : isEmpty);
          expect(tester.takeException(), isNull);
          verifyNever(() => rejectOrder.call());
          if (onTheWay) {
            verify(() => notify.call()).called(1);
          } else {
            verify(() => collect.call(5, any())).called(1);
          }
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await cubit.close();
          await getIt.reset();
        }
      },
    );
  }

  Future<void> startNextSession(
    DriverSessionCubit cubit, {
    CaptainOrderEntity? active,
  }) async {
    storage.beginLogout();
    cubit.reset();
    expect(cubit.state, const DriverSessionInitial());
    await activeOrderStore.clear();
    await storage.clearSession();
    storage.endLogout();
    await storage.saveUserProfile(
      userId: 2,
      fullName: 'Next driver',
      phoneNumber: 'test-phone',
    );
    await storage.setUserRole('driver');
    if (active != null) await activeOrderStore.save(active);
    when(() => getStatus.call()).thenAnswer((_) async => const Success(false));
    when(
      () => getAvailableOrder.call(),
    ).thenAnswer((_) async => Success(active));
    cubit.ensureStarted();
    await settleRequests();
  }

  for (final cached in [false, true]) {
    test('cold start replaces cached $cached with server ${!cached}', () async {
      await activeOrderStore.saveIsAvailable(cached);
      final response = Completer<Result<bool>>();
      when(() => getStatus.call()).thenAnswer((_) => response.future);
      final cubit = buildCubit();
      addTearDown(cubit.close);

      expect(cubit.state.availabilitySync, AvailabilitySync.checking);
      expect(cubit.state.isAvailable, isFalse);
      expect(activeOrderStore.readIsAvailable(), cached);
      await cubit.toggleAvailability();
      verifyNever(() => updateStatus.call(any()));
      verifyNever(() => getAvailableOrder.call());

      response.complete(Success(!cached));
      await settleRequests();
      expect(cubit.state.availabilitySync, AvailabilitySync.confirmed);
      expect(cubit.state.isAvailable, !cached);
      expect(activeOrderStore.readIsAvailable(), !cached);
      verify(() => getStatus.call()).called(1);
      verify(() => getAvailableOrder.call()).called(1);
      verifyNever(() => updateStatus.call(any()));
    });
  }

  for (final cached in <bool?>[null, true]) {
    test(
      'failed startup status leaves cache $cached untouched and unknown',
      () async {
        if (cached != null) await activeOrderStore.saveIsAvailable(cached);
        when(
          () => getStatus.call(),
        ).thenAnswer((_) async => const Failure('unreachable'));
        final cubit = buildCubit();
        addTearDown(cubit.close);
        await settleRequests();

        expect(cubit.state.availabilitySync, AvailabilitySync.failed);
        expect(prefs.getBool('captain_is_available'), cached);
        await cubit.toggleAvailability();
        verifyNever(() => updateStatus.call(any()));
        verify(() => getAvailableOrder.call()).called(1);
      },
    );
  }

  testWidgets('offline startup reconnects and restores periodic reconciliation', (
    tester,
  ) async {
    await activeOrderStore.saveIsAvailable(true);
    final events = StreamController<List<ConnectivityResult>>();
    final network = ConnectivityCubit(
      initial: ConnectivityResult.none,
      stream: events.stream,
    );
    final cubit = DriverSessionCubit(
      getAvailableOrder,
      acceptOrder,
      rejectOrder,
      deliverOrder,
      updateStatus,
      getStatus,
      activeOrderStore,
      network,
      storage,
    );
    try {
      await tester.pump();
      expect(cubit.state.availabilitySync, AvailabilitySync.offline);
      expect(activeOrderStore.readIsAvailable(), isTrue);
      await cubit.toggleAvailability();
      await tester.pump(DriverSessionCubit.pollInterval * 2);
      verifyNever(() => getStatus.call());
      verifyNever(() => getAvailableOrder.call());

      when(() => getStatus.call()).thenAnswer((_) async => const Success(true));
      events.add([ConnectivityResult.wifi]);
      await tester.pump();
      expect(cubit.state.availabilitySync, AvailabilitySync.confirmed);
      expect(cubit.state.isAvailable, isTrue);
      verify(() => getStatus.call()).called(1);
      verify(() => getAvailableOrder.call()).called(1);

      // A subsequent disconnect must pause an already-running timer, not just
      // skip startup. Reconnect must restore it even when the server says false.
      events.add([ConnectivityResult.none]);
      await tester.pump();
      expect(cubit.state.isAvailable, isTrue);
      expect(cubit.state.availabilitySync, AvailabilitySync.offline);
      await tester.pump(DriverSessionCubit.pollInterval * 2);
      verifyNever(() => getStatus.call());
      verifyNever(() => getAvailableOrder.call());

      when(
        () => getStatus.call(),
      ).thenAnswer((_) async => const Success(false));
      events.add([ConnectivityResult.wifi]);
      await tester.pump();
      expect(cubit.state.isAvailable, isFalse);
      expect(cubit.state.availabilitySync, AvailabilitySync.confirmed);
      verify(() => getStatus.call()).called(1);
      verify(() => getAvailableOrder.call()).called(1);
      for (var tick = 0; tick < 2; tick++) {
        await tester.pump(DriverSessionCubit.pollInterval);
        verify(() => getStatus.call()).called(1);
        verify(() => getAvailableOrder.call()).called(1);
      }
      verifyNever(() => updateStatus.call(any()));
    } finally {
      await cubit.close();
      // Close before network cancels its subscription; otherwise close()
      // returns Dart's shared root-zone future and escapes fake-time draining.
      await events.close();
      await network.close();
    }
  });

  for (final status in ['PENDING', 'IN_PROGRESS']) {
    test(
      'startup recovers $status assignment while server status is false',
      () async {
        final assigned = order(1, status: status);
        when(
          () => getAvailableOrder.call(),
        ).thenAnswer((_) async => Success(assigned));
        final cubit = buildCubit();
        addTearDown(cubit.close);
        await settleRequests();

        expect(cubit.state.isAvailable, isFalse);
        expect(cubit.state.availabilitySync, AvailabilitySync.confirmed);
        expect(
          cubit.state.activeOrder,
          status == 'IN_PROGRESS' ? assigned : isNull,
        );
        expect(
          cubit.state.availableOffer,
          status == 'PENDING' ? assigned : isNull,
        );
        expect(
          activeOrderStore.read(),
          status == 'IN_PROGRESS' ? assigned : isNull,
        );
        verify(() => getStatus.call()).called(1);
        verify(() => getAvailableOrder.call()).called(1);
        verifyNever(() => acceptOrder.call());
        verifyNever(() => updateStatus.call(any()));
      },
    );
  }

  test(
    'refreshNow reads status and assignment even after becoming unavailable',
    () async {
      when(() => getStatus.call()).thenAnswer((_) async => const Success(true));
      final cubit = buildCubit();
      addTearDown(cubit.close);
      await settleRequests();
      expect(cubit.state.isAvailable, isTrue);
      final assigned = order(3, status: 'PENDING');
      when(
        () => getStatus.call(),
      ).thenAnswer((_) async => const Success(false));
      when(
        () => getAvailableOrder.call(),
      ).thenAnswer((_) async => Success(assigned));

      await cubit.refreshNow();

      expect(cubit.state.isAvailable, isFalse);
      expect(cubit.state.availabilitySync, AvailabilitySync.confirmed);
      expect(cubit.state.availableOffer, assigned);
      verify(() => getStatus.call()).called(2);
      verify(() => getAvailableOrder.call()).called(2);
      verifyNever(() => updateStatus.call(any()));
    },
  );

  test(
    'repeated failed status and assignment reads preserve cached active order',
    () async {
      final active = order(1);
      await activeOrderStore.save(active);
      await activeOrderStore.saveIsAvailable(true);
      when(
        () => getStatus.call(),
      ).thenAnswer((_) async => const Failure('timeout'));
      when(
        () => getAvailableOrder.call(),
      ).thenAnswer((_) async => const Failure('timeout'));
      final cubit = buildCubit();
      addTearDown(cubit.close);
      await settleRequests();
      for (var i = 0; i < 3; i++) {
        await cubit.refreshNow();
        expect(cubit.state.activeOrder, active);
        expect(cubit.state.availabilitySync, AvailabilitySync.failed);
        expect(activeOrderStore.read(), active);
        expect(activeOrderStore.readCompleted(), isEmpty);
        expect(activeOrderStore.readIsAvailable(), isTrue);
      }
      verify(() => getStatus.call()).called(4);
      verify(() => getAvailableOrder.call()).called(4);
      verifyNever(() => updateStatus.call(any()));
    },
  );

  test(
    'older status refresh cannot overwrite a newer confirmed value',
    () async {
      final cubit = buildCubit();
      addTearDown(cubit.close);
      await settleRequests();
      final oldResponse = Completer<Result<bool>>();
      when(() => getStatus.call()).thenAnswer((_) => oldResponse.future);
      final oldRefresh = cubit.refreshNow();
      when(() => getStatus.call()).thenAnswer((_) async => const Success(true));
      await cubit.refreshNow();
      final latest = cubit.state;
      expect(latest.isAvailable, isTrue);

      oldResponse.complete(const Success(false));
      await oldRefresh;

      expect(cubit.state, same(latest));
      expect(cubit.state.availabilitySync, AvailabilitySync.confirmed);
      expect(activeOrderStore.readIsAvailable(), isTrue);
      verify(() => getStatus.call()).called(3);
      verify(() => getAvailableOrder.call()).called(2);
    },
  );

  test(
    'late pre-disconnect status cannot replace offline state or cache',
    () async {
      when(() => getStatus.call()).thenAnswer((_) async => const Success(true));
      final cubit = buildCubit();
      addTearDown(cubit.close);
      await settleRequests();
      final response = Completer<Result<bool>>();
      when(() => getStatus.call()).thenAnswer((_) => response.future);
      final refresh = cubit.refreshNow();
      connectivityStream.add([ConnectivityResult.none]);
      await settleRequests();
      response.complete(const Success(false));
      await refresh;

      expect(cubit.state.availabilitySync, AvailabilitySync.offline);
      expect(cubit.state.isAvailable, isTrue);
      expect(activeOrderStore.readIsAvailable(), isTrue);
      verify(() => getAvailableOrder.call()).called(1);
      verifyNever(() => updateStatus.call(any()));
    },
  );

  for (final status in ['PENDING', 'IN_PROGRESS']) {
    test(
      'older $status assignment read cannot replace a newer refresh',
      () async {
        final cubit = buildCubit();
        addTearDown(cubit.close);
        await settleRequests();
        final response = Completer<Result<CaptainOrderEntity?>>();
        final requested = Completer<void>();
        when(() => getAvailableOrder.call()).thenAnswer((_) {
          requested.complete();
          return response.future;
        });
        final older = cubit.refreshNow();
        await requested.future;
        final latestOffer = order(2, status: 'PENDING');
        when(
          () => getAvailableOrder.call(),
        ).thenAnswer((_) async => Success(latestOffer));
        await cubit.refreshNow();
        final latest = cubit.state;

        response.complete(Success(order(1, status: status)));
        await older;

        expect(cubit.state, same(latest));
        expect(cubit.state.availableOffer, latestOffer);
        expect(cubit.state.activeOrder, isNull);
        expect(activeOrderStore.read(), isNull);
        expect(activeOrderStore.readCompleted(), isEmpty);
        verify(() => getStatus.call()).called(3);
        verify(() => getAvailableOrder.call()).called(3);
      },
    );
  }

  for (final lostResponse in [false, true]) {
    test(
      'toggle serializes through GET confirmation, lost response: $lostResponse',
      () async {
        final cubit = buildCubit();
        addTearDown(cubit.close);
        await settleRequests();
        final post = Completer<Result<void>>();
        final confirmation = Completer<Result<bool>>();
        final confirmationRequested = Completer<void>();
        when(() => updateStatus.call(true)).thenAnswer((_) => post.future);
        when(() => getStatus.call()).thenAnswer((_) {
          confirmationRequested.complete();
          return confirmation.future;
        });
        final toggle = cubit.toggleAvailability();
        expect(cubit.state.availabilitySync, AvailabilitySync.updating);
        expect(cubit.state.isAvailable, isFalse);
        expect(activeOrderStore.readIsAvailable(), isFalse);
        await cubit.toggleAvailability();
        await cubit.refreshNow();
        expect(confirmationRequested.isCompleted, isFalse);

        post.complete(
          lostResponse ? const Failure('lost response') : const Success(null),
        );
        await confirmationRequested.future;
        expect(cubit.state.availabilitySync, AvailabilitySync.checking);
        expect(cubit.state.isAvailable, isFalse);
        expect(activeOrderStore.readIsAvailable(), isFalse);
        await cubit.toggleAvailability();
        confirmation.complete(const Success(true));
        await toggle;

        expect(cubit.state.availabilitySync, AvailabilitySync.confirmed);
        expect(cubit.state.isAvailable, isTrue);
        expect(activeOrderStore.readIsAvailable(), isTrue);
        verify(() => updateStatus.call(true)).called(1);
        verifyNever(() => updateStatus.call(false));
        verify(() => getStatus.call()).called(2);
        verify(() => getAvailableOrder.call()).called(2);
      },
    );
  }

  test(
    'successful no-op POST never advertises true against authoritative GET',
    () async {
      final cubit = buildCubit();
      addTearDown(cubit.close);
      await settleRequests();
      final states = <DriverSessionState>[];
      final subscription = cubit.stream.listen(states.add);
      addTearDown(subscription.cancel);
      when(
        () => updateStatus.call(true),
      ).thenAnswer((_) async => const Success(null));

      await cubit.toggleAvailability();
      await settleRequests();

      expect(
        states.map((state) => state.availabilitySync),
        containsAllInOrder([
          AvailabilitySync.updating,
          AvailabilitySync.checking,
          AvailabilitySync.confirmed,
        ]),
      );
      expect(states.every((state) => !state.isAvailable), isTrue);
      expect(cubit.state.isAvailable, isFalse);
      expect(cubit.state.availabilitySync, AvailabilitySync.confirmed);
      expect(activeOrderStore.readIsAvailable(), isFalse);
      verify(() => updateStatus.call(true)).called(1);
      verify(() => getStatus.call()).called(2);
      verify(() => getAvailableOrder.call()).called(2);
    },
  );

  test(
    'failed toggle confirmation stays unknown and cannot trigger another POST',
    () async {
      when(() => getStatus.call()).thenAnswer((_) async => const Success(true));
      final cubit = buildCubit();
      addTearDown(cubit.close);
      await settleRequests();
      when(
        () => updateStatus.call(false),
      ).thenAnswer((_) async => const Failure('timeout'));
      when(
        () => getStatus.call(),
      ).thenAnswer((_) async => const Failure('unreachable'));

      await cubit.toggleAvailability();
      await cubit.toggleAvailability();

      expect(cubit.state.availabilitySync, AvailabilitySync.failed);
      expect(cubit.state.isAvailable, isTrue);
      expect(activeOrderStore.readIsAvailable(), isTrue);
      verify(() => updateStatus.call(false)).called(1);
      verify(() => getStatus.call()).called(2);
      verify(() => getAvailableOrder.call()).called(2);
    },
  );

  for (final available in [false, true]) {
    test(
      'disconnect preserves confirmed $available without server writes',
      () async {
        when(
          () => getStatus.call(),
        ).thenAnswer((_) async => Success(available));
        final cubit = buildCubit();
        addTearDown(cubit.close);
        await settleRequests();
        expect(cubit.state.availabilitySync, AvailabilitySync.confirmed);

        connectivityStream.add([ConnectivityResult.none]);
        await settleRequests();
        await cubit.toggleAvailability();
        await cubit.refreshNow();

        expect(cubit.state.isAvailable, available);
        expect(cubit.state.availabilitySync, AvailabilitySync.offline);
        expect(activeOrderStore.readIsAvailable(), available);
        verify(() => getStatus.call()).called(1);
        verify(() => getAvailableOrder.call()).called(1);
        verifyNever(() => updateStatus.call(any()));
      },
    );
  }

  for (final status in ['PENDING', 'IN_PROGRESS']) {
    test(
      'ignores a late $status poll after reset and init in the same session',
      () async {
        final cubit = buildCubit();
        addTearDown(cubit.close);
        await settleRequests();
        final response = Completer<Result<CaptainOrderEntity?>>();
        when(() => getAvailableOrder.call()).thenAnswer((_) => response.future);
        final generation = storage.sessionGeneration;
        final poll = cubit.refreshAvailableOrder();
        cubit.reset();
        expect(cubit.state, const DriverSessionInitial());
        when(
          () => getAvailableOrder.call(),
        ).thenAnswer((_) async => const Success(null));
        cubit.ensureStarted();
        expect(storage.sessionGeneration, generation);
        await settleRequests();
        final nextState = cubit.state;

        response.complete(Success(order(1, status: status)));
        await poll;

        expect(cubit.state, same(nextState));
        expect(cubit.state.availableOffer, isNull);
        expect(cubit.state.activeOrder, isNull);
        expect(activeOrderStore.read(), isNull);
        expect(activeOrderStore.readCompleted(), isEmpty);
        expect(activeOrderStore.readIsAvailable(), isFalse);
        verify(() => getAvailableOrder.call()).called(3);
        verify(() => getStatus.call()).called(2);
      },
    );
  }

  for (final waitForStatus in [false, true]) {
    test('ignores a late busy ${waitForStatus ? 'status' : 'assignment'} '
        'response in the next session', () async {
      await activeOrderStore.save(order(1));
      when(
        () => getAvailableOrder.call(),
      ).thenAnswer((_) async => Success(order(1)));
      final cubit = buildCubit();
      addTearDown(cubit.close);
      await settleRequests();
      final assignment = Completer<Result<CaptainOrderEntity?>>();
      final status = Completer<Result<bool>>();
      final assignmentRequested = Completer<void>();
      when(() => getAvailableOrder.call()).thenAnswer((_) {
        assignmentRequested.complete();
        return assignment.future;
      });
      when(() => getStatus.call()).thenAnswer((_) => status.future);
      final poll = cubit.refreshNow();
      if (!waitForStatus) {
        status.complete(const Success(false));
        await assignmentRequested.future;
      }

      final nextOrder = order(2);
      await startNextSession(cubit, active: nextOrder);
      final nextState = cubit.state;
      if (waitForStatus) {
        status.complete(const Success(true));
      } else {
        assignment.complete(const Success(null));
      }
      await poll;

      expect(cubit.state, same(nextState));
      expect(activeOrderStore.read(), nextOrder);
      expect(activeOrderStore.readCompleted(), isEmpty);
      expect(activeOrderStore.readIsAvailable(), isFalse);
      verify(() => getAvailableOrder.call()).called(waitForStatus ? 2 : 3);
      verify(() => getStatus.call()).called(3);
      verifyNever(() => updateStatus.call(any()));
    });
  }

  test('late availability success cannot affect the next session', () async {
    final response = Completer<Result<void>>();
    when(() => updateStatus.call(true)).thenAnswer((_) => response.future);
    final cubit = buildCubit();
    addTearDown(cubit.close);
    await settleRequests();
    final toggle = cubit.toggleAvailability();
    await startNextSession(cubit);
    final nextState = cubit.state;

    response.complete(const Success(null));
    await toggle;

    expect(cubit.state, same(nextState));
    expect(activeOrderStore.read(), isNull);
    expect(activeOrderStore.readCompleted(), isEmpty);
    expect(activeOrderStore.readIsAvailable(), isFalse);
    verify(() => getAvailableOrder.call()).called(2);
    verify(() => getStatus.call()).called(2);
    verify(() => updateStatus.call(true)).called(1);
  });

  test('late accept confirmation cannot replace the next session', () async {
    when(
      () => getAvailableOrder.call(),
    ).thenAnswer((_) async => Success(order(1, status: 'PENDING')));
    when(
      () => acceptOrder.call(),
    ).thenAnswer((_) async => const Failure('timeout'));
    final cubit = buildCubit();
    addTearDown(cubit.close);
    await settleRequests();
    final response = Completer<Result<CaptainOrderEntity?>>();
    when(() => getAvailableOrder.call()).thenAnswer((_) => response.future);
    final accepting = cubit.acceptCurrentOffer();
    await settleRequests();
    await startNextSession(cubit, active: order(2));
    final nextState = cubit.state;
    response.complete(Success(order(1)));
    await accepting;
    expect(cubit.state, same(nextState));
    expect(activeOrderStore.read(), order(2));
    verifyNever(() => rejectOrder.call());
  });

  test('late accept success cannot replace the next active order', () async {
    final offer = order(1, status: 'PENDING');
    await activeOrderStore.saveIsAvailable(true);
    when(
      () => getAvailableOrder.call(),
    ).thenAnswer((_) async => Success(offer));
    final response = Completer<Result<String>>();
    when(() => acceptOrder.call()).thenAnswer((_) => response.future);
    final cubit = buildCubit();
    addTearDown(cubit.close);
    await cubit.stream.firstWhere((state) => state.availableOffer == offer);
    final accepting = cubit.acceptCurrentOffer();
    final nextOrder = order(2);
    await startNextSession(cubit, active: nextOrder);
    final nextState = cubit.state;

    response.complete(const Success('IN_PROGRESS'));
    await accepting;

    expect(cubit.state, same(nextState));
    expect(activeOrderStore.read(), nextOrder);
    expect(activeOrderStore.readCompleted(), isEmpty);
    expect(activeOrderStore.readIsAvailable(), isFalse);
    verify(() => getAvailableOrder.call()).called(2);
    verify(() => acceptOrder.call()).called(1);
    verifyNever(() => rejectOrder.call());
  });

  test('paused completion cannot affect the next session', () async {
    final completedWritten = Completer<void>();
    final finishWrite = Completer<void>();
    final delayedPrefs = MockSharedPreferences();
    when(() => delayedPrefs.getString(any())).thenAnswer(
      (call) => prefs.getString(call.positionalArguments[0] as String),
    );
    when(() => delayedPrefs.getBool(any())).thenAnswer(
      (call) => prefs.getBool(call.positionalArguments[0] as String),
    );
    when(
      () => delayedPrefs.remove(any()),
    ).thenAnswer((call) => prefs.remove(call.positionalArguments[0] as String));
    when(() => delayedPrefs.setBool(any(), any())).thenAnswer(
      (call) => prefs.setBool(
        call.positionalArguments[0] as String,
        call.positionalArguments[1] as bool,
      ),
    );
    when(() => delayedPrefs.setString(any(), any())).thenAnswer((call) async {
      final key = call.positionalArguments[0] as String;
      final result = await prefs.setString(
        key,
        call.positionalArguments[1] as String,
      );
      if (key == 'captain_completed_orders') {
        completedWritten.complete();
        await finishWrite.future;
      }
      return result;
    });
    activeOrderStore = ActiveOrderStore(delayedPrefs);
    await activeOrderStore.save(order(1));
    when(
      () => getAvailableOrder.call(),
    ).thenAnswer((_) async => Success(order(1)));
    when(
      () => deliverOrder.call(),
    ).thenAnswer((_) async => const Success(null));
    final cubit = buildCubit();
    addTearDown(cubit.close);
    await settleRequests();
    final completing = cubit.completeActiveOrder();
    await completedWritten.future;

    final nextOrder = order(2);
    await startNextSession(cubit, active: nextOrder);
    final nextState = cubit.state;
    finishWrite.complete();
    await completing;

    expect(cubit.state, same(nextState));
    expect(activeOrderStore.read(), nextOrder);
    expect(activeOrderStore.readCompleted(), isEmpty);
    expect(activeOrderStore.readIsAvailable(), isFalse);
    verify(() => getAvailableOrder.call()).called(2);
    verify(() => getStatus.call()).called(2);
  });

  test('startup and actions require a driver outside logout', () async {
    await storage.setUserRole('customer');
    await activeOrderStore.saveIsAvailable(true);
    final cubit = buildCubit();
    addTearDown(cubit.close);
    cubit.ensureStarted();
    cubit.init();
    expect(cubit.state, const DriverSessionInitial());

    await storage.setUserRole('driver');
    storage.beginLogout();
    cubit.reset();
    cubit.ensureStarted();
    cubit.init();
    await cubit.refreshNow();
    await cubit.toggleAvailability();
    await cubit.reconcileActiveOrder(1);
    expect(cubit.state, const DriverSessionInitial());
    verifyNever(() => getAvailableOrder.call());
    verifyNever(() => updateStatus.call(any()));
    verifyNever(() => getStatus.call());

    storage.endLogout();
    await storage.setUserRole(null);
    cubit.ensureStarted();
    cubit.init();
    expect(cubit.state, const DriverSessionInitial());

    await storage.setUserRole('driver');
    cubit.ensureStarted();
    final started = cubit.state;
    expect(started, isA<DriverSessionReady>());
    expect(started.availabilitySync, AvailabilitySync.checking);
    expect(started.isAvailable, isFalse);
    cubit.ensureStarted();
    cubit.init();
    expect(cubit.state, same(started));
    await settleRequests();
    expect(cubit.state.availabilitySync, AvailabilitySync.confirmed);
    verify(() => getStatus.call()).called(1);
    verify(() => getAvailableOrder.call()).called(1);
  });

  for (final assignmentFails in [false, true]) {
    test(
      'startup locks availability until assignment is known, failure: $assignmentFails',
      () async {
        final response = Completer<Result<CaptainOrderEntity?>>();
        when(() => getAvailableOrder.call()).thenAnswer((_) => response.future);
        final cubit = buildCubit();
        addTearDown(cubit.close);
        await settleRequests();
        expect(
          cubit.state.availabilitySync,
          AvailabilitySync.checkingAssignment,
        );
        await cubit.toggleAvailability();
        verifyNever(() => updateStatus.call(any()));

        response.complete(
          assignmentFails ? const Failure('timeout') : Success(order(7)),
        );
        await settleRequests();
        expect(
          cubit.state.availabilitySync,
          assignmentFails
              ? AvailabilitySync.failed
              : AvailabilitySync.confirmed,
        );
        expect(cubit.state.activeOrder, assignmentFails ? isNull : order(7));
        await cubit.toggleAvailability();
        verifyNever(() => updateStatus.call(any()));
      },
    );
  }

  test(
    'reject reconciles availability and invalidates a pre-reject status read',
    () async {
      when(
        () => getAvailableOrder.call(),
      ).thenAnswer((_) async => Success(order(1, status: 'PENDING')));
      when(
        () => rejectOrder.call(),
      ).thenAnswer((_) async => const Success(null));
      final cubit = buildCubit();
      addTearDown(cubit.close);
      await settleRequests();
      expect(cubit.state.isAvailable, isFalse);
      final staleStatus = Completer<Result<bool>>();
      when(() => getStatus.call()).thenAnswer((_) => staleStatus.future);
      final staleRefresh = cubit.refreshNow();
      when(() => getStatus.call()).thenAnswer((_) async => const Success(true));
      when(
        () => getAvailableOrder.call(),
      ).thenAnswer((_) async => const Success(null));
      await cubit.declineCurrentOffer();
      expect(cubit.state.isAvailable, isTrue);
      expect(cubit.state.availabilitySync, AvailabilitySync.confirmed);
      staleStatus.complete(const Success(false));
      await staleRefresh;
      expect(cubit.state.isAvailable, isTrue);
      expect(activeOrderStore.readIsAvailable(), isTrue);
      verify(() => rejectOrder.call()).called(1);
    },
  );

  test(
    'app resume reconciles captains only, never customers or logout',
    () async {
      final api = MockApiClient();
      final history = MockOrdersHistoryStore();
      final coverage = MockCoverageController();
      final driver = MockDriverSessionCubit();
      when(() => api.checkAppCompatibility()).thenAnswer((_) async {});
      when(() => driver.refreshNow()).thenAnswer((_) async {});
      await getIt.reset();
      getIt.registerSingleton<ApiClient>(api);
      getIt.registerSingleton<OrdersHistoryStore>(history);
      getIt.registerSingleton<CoverageController>(coverage);
      getIt.registerSingleton<StorageService>(storage);
      getIt.registerSingleton<DriverSessionCubit>(driver);
      addTearDown(() async {
        await driver.close();
        await getIt.reset();
      });
      final observer = const App().createState() as WidgetsBindingObserver;
      observer.didChangeAppLifecycleState(AppLifecycleState.paused);
      verify(
        () => coverage.onLifecycleState(AppLifecycleState.paused),
      ).called(1);
      verifyNever(() => driver.refreshNow());
      observer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      verify(() => driver.refreshNow()).called(1);
      await storage.setUserRole('customer');
      observer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      await storage.setUserRole('driver');
      storage.beginLogout();
      observer.didChangeAppLifecycleState(AppLifecycleState.resumed);
      verifyNever(() => driver.refreshNow());
      verify(
        () => coverage.onLifecycleState(AppLifecycleState.resumed),
      ).called(3);
    },
  );

  for (final sync in [
    AvailabilitySync.checking,
    AvailabilitySync.checkingAssignment,
    AvailabilitySync.updating,
    AvailabilitySync.offline,
    AvailabilitySync.failed,
  ]) {
    testWidgets(
      'dashboard $sync disables switch instead of claiming availability',
      (tester) async {
        final cubit = MockDriverSessionCubit();
        whenListen(
          cubit,
          const Stream<DriverSessionState>.empty(),
          initialState: DriverSessionReady(
            completedOrders: const [],
            isAvailable: true,
            availabilitySync: sync,
          ),
        );
        addTearDown(cubit.close);
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider<DriverSessionCubit>.value(
              value: cubit,
              child: const Scaffold(body: DriverDashboardScreen()),
            ),
          ),
        );

        final toggle = tester.widget<Switch>(find.byType(Switch));
        expect(toggle.onChanged, isNull);
        expect(toggle.value, isFalse);
        expect(find.byIcon(Icons.sync_rounded), findsOneWidget);
        // Only the header power icon, not the confirmed-unavailable body.
        expect(find.byIcon(Icons.power_settings_new_rounded), findsOneWidget);
        await tester.tap(find.byType(Switch));
        await tester.pump();
        verifyNever(() => cubit.toggleAvailability());
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }
}
