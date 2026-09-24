import 'dart:async';
import 'package:bloc_test/bloc_test.dart';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/features/driver_home/data/active_order_store.dart';
import 'package:tawseel/features/driver_home/domain/entities/captain_order_entity.dart';
import 'package:tawseel/features/driver_home/domain/usecases/accept_order_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/deliver_order_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/get_available_order_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/get_captain_status_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/reject_order_usecase.dart';
import 'package:tawseel/features/driver_home/domain/usecases/update_status_usecase.dart';
import 'package:tawseel/features/driver_home/presentation/cubit/driver_session_cubit.dart';
import 'package:tawseel/features/driver_home/presentation/cubit/driver_session_state.dart';

class MockGetAvailableOrderUseCase extends Mock
    implements GetAvailableOrderUseCase {}

class MockAcceptOrderUseCase extends Mock implements AcceptOrderUseCase {}

class MockRejectOrderUseCase extends Mock implements RejectOrderUseCase {}

class MockDeliverOrderUseCase extends Mock implements DeliverOrderUseCase {}

class MockUpdateStatusUseCase extends Mock implements UpdateStatusUseCase {}

class MockGetCaptainStatusUseCase extends Mock
    implements GetCaptainStatusUseCase {}

class MockSharedPreferences extends Mock implements SharedPreferences {}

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
    connectivityStream = StreamController<List<ConnectivityResult>>();
    connectivity = ConnectivityCubit(
      initial: ConnectivityResult.wifi,
      stream: connectivityStream.stream,
    );
  });

  tearDown(() {
    connectivityStream.close();
    connectivity.close();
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
    cubit.ensureStarted();
  }

  blocTest<DriverSessionCubit, DriverSessionState>(
    'going offline while available forces isAvailable to false with a hint message, no backend call',
    build: buildCubit,
    seed: () =>
        const DriverSessionReady(completedOrders: [], isAvailable: true),
    act: (cubit) => connectivityStream.add([ConnectivityResult.none]),
    wait: const Duration(milliseconds: 10),
    expect: () => [
      isA<DriverSessionReady>()
          .having((s) => s.isAvailable, 'isAvailable', isFalse)
          .having((s) => s.snackbarMessage, 'snackbarMessage', isNotNull),
    ],
    verify: (_) => verifyNever(() => updateStatus.call(any())),
  );

  blocTest<DriverSessionCubit, DriverSessionState>(
    'going offline while already unavailable does nothing',
    build: buildCubit,
    seed: () =>
        const DriverSessionReady(completedOrders: [], isAvailable: false),
    act: (cubit) => connectivityStream.add([ConnectivityResult.none]),
    wait: const Duration(milliseconds: 10),
    expect: () => [],
  );

  for (final status in ['PENDING', 'IN_PROGRESS']) {
    blocTest<DriverSessionCubit, DriverSessionState>(
      'ignores a late $status poll after reset and init in the same session',
      build: buildCubit,
      seed: () =>
          const DriverSessionReady(completedOrders: [], isAvailable: true),
      act: (cubit) async {
        final response = Completer<Result<CaptainOrderEntity?>>();
        when(() => getAvailableOrder.call()).thenAnswer((_) => response.future);
        final generation = storage.sessionGeneration;
        final poll = cubit.refreshAvailableOrder();
        cubit.reset();
        expect(cubit.state, const DriverSessionInitial());
        cubit.ensureStarted();
        expect(storage.sessionGeneration, generation);

        response.complete(Success(order(1, status: status)));
        await poll;
      },
      expect: () => [
        const DriverSessionInitial(),
        const DriverSessionReady(completedOrders: [], isAvailable: false),
      ],
      verify: (_) {
        expect(activeOrderStore.read(), isNull);
        expect(activeOrderStore.readCompleted(), isEmpty);
        expect(prefs.containsKey('captain_is_available'), isFalse);
        verify(() => getAvailableOrder.call()).called(1);
      },
    );
  }

  for (final waitForStatus in [false, true]) {
    test('ignores a late busy ${waitForStatus ? 'status' : 'assignment'} '
        'response in the next session', () async {
      await activeOrderStore.save(order(1));
      final assignment = Completer<Result<CaptainOrderEntity?>>();
      final status = Completer<Result<bool>>();
      final statusRequested = Completer<void>();
      when(() => getAvailableOrder.call()).thenAnswer((_) => assignment.future);
      when(() => getStatus.call()).thenAnswer((_) {
        statusRequested.complete();
        return status.future;
      });
      final cubit = buildCubit();
      addTearDown(cubit.close);
      final poll = cubit.refreshNow();
      if (waitForStatus) {
        assignment.complete(const Success(null));
        await statusRequested.future;
      }

      final nextOrder = order(2);
      await startNextSession(cubit, active: nextOrder);
      final nextState = cubit.state;
      status.complete(const Success(true));
      if (!waitForStatus) assignment.complete(const Success(null));
      await poll;

      expect(cubit.state, same(nextState));
      expect(activeOrderStore.read(), nextOrder);
      expect(activeOrderStore.readCompleted(), isEmpty);
      expect(prefs.containsKey('captain_is_available'), isFalse);
      verify(() => getAvailableOrder.call()).called(1);
      if (waitForStatus) {
        verify(() => getStatus.call()).called(1);
      } else {
        verifyNever(() => getStatus.call());
      }
    });
  }

  test('late availability success cannot affect the next session', () async {
    final response = Completer<Result<void>>();
    when(() => updateStatus.call(true)).thenAnswer((_) => response.future);
    final cubit = buildCubit();
    addTearDown(cubit.close);
    final toggle = cubit.toggleAvailability();
    await startNextSession(cubit);
    final nextState = cubit.state;

    response.complete(const Success(null));
    await toggle;

    expect(cubit.state, same(nextState));
    expect(activeOrderStore.read(), isNull);
    expect(activeOrderStore.readCompleted(), isEmpty);
    expect(prefs.containsKey('captain_is_available'), isFalse);
    verifyNever(() => getAvailableOrder.call());
    verify(() => updateStatus.call(true)).called(1);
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
    expect(prefs.containsKey('captain_is_available'), isFalse);
    verify(() => getAvailableOrder.call()).called(1);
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
      () => deliverOrder.call(),
    ).thenAnswer((_) async => const Success(null));
    final cubit = buildCubit();
    addTearDown(cubit.close);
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
    expect(prefs.containsKey('captain_is_available'), isFalse);
    verifyNever(() => getAvailableOrder.call());
    verifyNever(() => getStatus.call());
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
    await cubit.releaseInvalidOrder();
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
    expect(started.isAvailable, isTrue);
    cubit.ensureStarted();
    expect(cubit.state, same(started));
    verify(() => getAvailableOrder.call()).called(1);
  });
}
