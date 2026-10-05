import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/api_client.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/features/driver_dashboard/presentation/views/driver_dashboard_screen.dart';
import 'package:tawseel/features/driver_home/data/active_order_store.dart';
import 'package:tawseel/features/driver_home/data/collected_shops_store.dart';
import 'package:tawseel/features/driver_home/data/datasources/captain_order_remote_datasource.dart';
import 'package:tawseel/features/driver_home/data/models/captain_order_model.dart';
import 'package:tawseel/features/driver_home/data/repositories/captain_order_repository_impl.dart';
import 'package:tawseel/features/driver_home/domain/entities/captain_order_entity.dart';
import 'package:tawseel/features/driver_home/domain/repositories/captain_order_repository.dart';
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
import 'package:tawseel/features/driver_order_details/presentation/views/order_completion_screen.dart';
import 'package:tawseel/features/driver_order_details/presentation/widgets/captain_shipments_card.dart';

class _Repository extends Mock implements CaptainOrderRepository {}

class _Api extends Mock implements ApiClient {}

Map<String, dynamic> _json({bool legacy = false, int count = 3}) => {
  'id': 41,
  'order_id': 'TEST-41',
  'type': 'SHIPPING',
  'orderStatus': 'IN_PROGRESS',
  'ShippingType': 'INTERNAL',
  'DeliveryCost': '30.00',
  'collectedPrice': '65.50',
  'senderName': 'Shared sender',
  'senderPhone': 'sender-phone',
  'senderAddress': 'Shared pickup',
  'receiverName': 'Legacy receiver',
  'receiverPhone': 'legacy-phone',
  'createdAt': '2026-10-05T00:00:00Z',
  if (!legacy) ...{
    'vehicleType': 'TOKTOK',
    'shipments': [
      for (var sequence = count; sequence > 0; sequence--)
        {
          'id': 100 + sequence,
          'sequence': sequence,
          'receiverName': 'Recipient $sequence',
          'receiverPhone': 'phone-$sequence',
          'receiverAddress': 'Address $sequence',
          'notes': 'Parcel contents $sequence',
          'collectedPrice': '20.50',
          'status': 'PENDING',
          'deliveredAt': null,
        },
    ],
  },
};

CaptainOrderEntity _order({bool legacy = false, int count = 3}) =>
    CaptainOrderModel.fromJson(_json(legacy: legacy, count: count)).toEntity();

Result<CaptainShipmentDelivery> _delivered(
  int shipmentId, {
  bool finalChild = false,
}) => Success(
  CaptainShipmentDelivery(
    orderId: 41,
    shipmentId: shipmentId,
    status: finalChild ? 'COMPLETED' : 'IN_PROGRESS',
  ),
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _Repository repository;
  late SharedPreferences prefs;
  late StorageService storage;
  late ActiveOrderStore store;
  late ConnectivityCubit connectivity;
  late StreamController<List<ConnectivityResult>> network;
  CaptainOrderEntity? remote;

  setUp(() async {
    SharedPreferences.setMockInitialValues({
      'user_role': 'driver',
      'user_id': 1,
    });
    prefs = await SharedPreferences.getInstance();
    storage = StorageService(prefs);
    store = ActiveOrderStore(prefs);
    repository = _Repository();
    remote = _order();
    when(
      () => repository.getAvailableOrder(),
    ).thenAnswer((_) async => Success(remote));
    when(
      () => repository.getStatus(),
    ).thenAnswer((_) async => const Success(false));
    network = StreamController<List<ConnectivityResult>>();
    connectivity = ConnectivityCubit(
      initial: ConnectivityResult.wifi,
      stream: network.stream,
    );
  });

  tearDown(() async {
    await network.close();
    await connectivity.close();
    await getIt.reset();
  });

  DriverSessionCubit buildCubit() {
    final cubit = DriverSessionCubit(
      GetAvailableOrderUseCase(repository),
      AcceptOrderUseCase(repository),
      RejectOrderUseCase(repository),
      DeliverOrderUseCase(repository),
      UpdateStatusUseCase(repository),
      GetCaptainStatusUseCase(repository),
      store,
      connectivity,
      storage,
    );
    addTearDown(() async {
      if (!cubit.isClosed) await cubit.close();
    });
    return cubit;
  }

  Future<void> settle() => Future<void>.delayed(Duration.zero);

  test(
    'JSON and active/completed cache preserve children, money, pickup and vehicle',
    () async {
      final json = _json();
      (json['shipments'] as List).first['deliveredAt'] = '2026-10-05T01:00:00Z';
      (json['shipments'] as List).first['status'] = 'COMPLETED';
      final model = CaptainOrderModel.fromJson(json);
      final order = model.toEntity();
      expect(order.shipments.map((s) => s.sequence), [1, 2, 3]);
      expect(
        order.shipments.first.toJson().keys,
        unorderedEquals([
          'id',
          'sequence',
          'receiverName',
          'receiverPhone',
          'receiverAddress',
          'notes',
          'collectedPrice',
          'status',
          'deliveredAt',
        ]),
      );
      expect(
        CaptainOrderModel.fromJson(
          jsonDecode(jsonEncode(model.toJson())),
        ).toEntity(),
        order,
      );
      await store.save(order);
      expect(store.read(), order);
      expect(store.read()!.collectedPrice, 65.5);
      expect(store.read()!.senderAddress, 'Shared pickup');
      expect(store.read()!.shipments.first.notes, 'Parcel contents 1');
      expect(
        store.read()!.shipments.last.deliveredAt,
        DateTime.utc(2026, 10, 5, 1),
      );
      await store.complete(isCurrentSession: () => true);
      expect(store.readCompleted(), [order]);
    },
  );

  test(
    'old cache absent fields and empty children retain legacy discrimination',
    () async {
      final json = _json(legacy: true)
        ..remove('collectedPrice')
        ..remove('senderAddress');
      await prefs.setString('captain_active_order', jsonEncode(json));
      expect(store.read()!.hasShipments, isFalse);
      expect(store.read()!.collectedPrice, 0);
      expect(store.read()!.senderAddress, isNull);
      expect(
        CaptainOrderModel.fromJson({
          ...json,
          'shipments': [],
        }).toEntity().hasShipments,
        isFalse,
      );
      expect(_order(count: 1).hasShipments, isTrue);
      expect(_order().vehicleLabel, 'توك توك');
      for (final entry in {'MOTORCYCLE': 'موتوسيكل', 'CAR': 'سيارة'}.entries) {
        expect(
          CaptainOrderModel.fromJson({
            ..._json(),
            'vehicleType': entry.key,
          }).toEntity().vehicleLabel,
          entry.value,
        );
      }
    },
  );

  test(
    'out-of-order partial delivery keeps captain busy and fixed numbering; only final frees',
    () async {
      final cubit = buildCubit();
      await settle();
      when(
        () => repository.deliverShipment(41, 102),
      ).thenAnswer((_) async => _delivered(102));
      await cubit.completeShipment(41, 102);
      expect(cubit.state.activeOrder!.status, 'IN_PROGRESS');
      expect(cubit.state.activeOrder!.shipments.map((s) => s.sequence), [
        1,
        2,
        3,
      ]);
      expect(cubit.state.activeOrder!.shipments.map((s) => s.isCompleted), [
        false,
        true,
        false,
      ]);
      expect(cubit.state.activeOrder!.shipmentProgress, 'تم تسليم ١ من ٣');
      expect(cubit.state.isAvailable, isFalse);
      expect(store.readCompleted(), isEmpty);
      expect(store.read(), cubit.state.activeOrder);
      await cubit.completeActiveOrder();
      verifyNever(() => repository.deliverOrder());
      await cubit.completeShipment(41, 102);
      verify(() => repository.deliverShipment(41, 102)).called(1);
      when(
        () => repository.deliverShipment(41, 101),
      ).thenAnswer((_) async => _delivered(101));
      await cubit.completeShipment(41, 101);
      expect(cubit.state.activeOrder!.deliveredShipmentCount, 2);
      remote = null;
      when(
        () => repository.deliverShipment(41, 103),
      ).thenAnswer((_) async => _delivered(103, finalChild: true));
      await cubit.completeShipment(41, 103);
      expect(cubit.state.activeOrder, isNull);
      expect(store.read(), isNull);
      expect(store.readCompleted().single.status, 'COMPLETED');
      expect(store.readCompleted().single.deliveredShipmentCount, 3);
    },
  );

  test(
    'one-child new order uses child endpoint and completes on server confirmation',
    () async {
      remote = _order(count: 1);
      final cubit = buildCubit();
      await settle();
      remote = null;
      when(
        () => repository.deliverShipment(41, 101),
      ).thenAnswer((_) async => _delivered(101, finalChild: true));
      await cubit.completeActiveOrder();
      await cubit.completeShipment(41, 101);
      expect(cubit.state.activeOrder, isNull);
      verifyNever(() => repository.deliverOrder());
    },
  );

  test(
    'failure retains active cache and retries same child; duplicate in-flight requests blocked',
    () async {
      final cubit = buildCubit();
      await settle();
      final original = cubit.state.activeOrder;
      final request = Completer<Result<CaptainShipmentDelivery>>();
      when(
        () => repository.deliverShipment(41, 102),
      ).thenAnswer((_) => request.future);
      final delivering = cubit.completeShipment(41, 102);
      await cubit.completeShipment(41, 102);
      await cubit.completeShipment(41, 101);
      expect((cubit.state as DriverSessionReady).deliveringShipmentId, 102);
      verifyNever(() => repository.deliverShipment(41, 101));
      request.complete(const Failure('network timeout'));
      await delivering;
      expect(cubit.state.activeOrder, original);
      expect(store.read(), original);
      expect((cubit.state as DriverSessionReady).isDelivering, isFalse);
      when(
        () => repository.getAvailableOrder(),
      ).thenAnswer((_) async => const Failure('read timeout'));
      await cubit.refreshNow();
      await cubit.refreshNow();
      expect(store.read(), original);
      when(
        () => repository.deliverShipment(41, 102),
      ).thenAnswer((_) async => _delivered(102));
      await cubit.completeShipment(41, 102);
      expect(cubit.state.activeOrder!.deliveredShipmentCount, 1);
      verify(() => repository.deliverShipment(41, 102)).called(2);
    },
  );

  test(
    'same-ID poll updates fields and completion merges latest child data',
    () async {
      final cubit = buildCubit();
      await settle();
      final request = Completer<Result<CaptainShipmentDelivery>>();
      when(
        () => repository.deliverShipment(41, 102),
      ).thenAnswer((_) => request.future);
      final delivering = cubit.completeShipment(41, 102);
      final json = _json()..['senderAddress'] = 'Updated pickup';
      (json['shipments'] as List).last['status'] = 'COMPLETED';
      (json['shipments'] as List).last['deliveredAt'] = '2026-10-05T01:00:00Z';
      remote = CaptainOrderModel.fromJson(json).toEntity();
      await cubit.refreshNow();
      expect(cubit.state.activeOrder, remote);
      expect(store.read(), remote);
      request.complete(_delivered(102));
      await delivering;
      expect(cubit.state.activeOrder!.senderAddress, 'Updated pickup');
      expect(cubit.state.activeOrder!.deliveredShipmentCount, 2);
      expect(cubit.state.activeOrder!.shipments.first.deliveredAt, isNotNull);
      expect(store.read(), cubit.state.activeOrder);
    },
  );

  test(
    'pre-success GET arriving late cannot revert confirmed child progress',
    () async {
      final cubit = buildCubit();
      await settle();
      final response = Completer<Result<CaptainOrderEntity?>>();
      final requested = Completer<void>();
      when(() => repository.getAvailableOrder()).thenAnswer((_) {
        requested.complete();
        return response.future;
      });
      final poll = cubit.refreshNow();
      await requested.future;
      when(
        () => repository.deliverShipment(41, 102),
      ).thenAnswer((_) async => _delivered(102));
      await cubit.completeShipment(41, 102);
      response.complete(Success(_order()));
      await poll;
      expect(cubit.state.activeOrder!.deliveredShipmentCount, 1);
      expect(store.read(), cubit.state.activeOrder);
    },
  );

  for (final nextStatus in ['absent', 'PENDING', 'IN_PROGRESS', 'COMPLETED']) {
    test(
      'terminal $nextStatus GET after final child commit waits for PATCH reply and preserves history',
      () async {
        final initial = _order();
        remote = initial.copyWith(
          shipments: initial.numberedShipments
              .map((child) => child.id == 102 ? child : child.completed())
              .toList(),
        );
        final active = remote!;
        final cubit = buildCubit();
        await settle();
        final read = Completer<Result<CaptainOrderEntity?>>();
        final readStarted = Completer<void>();
        when(() => repository.getAvailableOrder()).thenAnswer((_) {
          readStarted.complete();
          return read.future;
        });
        final poll = cubit.refreshNow();
        await readStarted.future;
        final patch = Completer<Result<CaptainShipmentDelivery>>();
        when(
          () => repository.deliverShipment(41, 102),
        ).thenAnswer((_) => patch.future);
        final delivering = cubit.completeShipment(41, 102);
        final next = nextStatus == 'absent' || nextStatus == 'COMPLETED'
            ? null
            : CaptainOrderModel.fromJson({
                ..._json(),
                'id': 42,
                'orderStatus': nextStatus,
              }).toEntity();
        // Server commit has freed this captain before the PATCH response arrives.
        remote = next;
        read.complete(
          Success(
            nextStatus == 'COMPLETED'
                ? active.copyWith(status: 'COMPLETED')
                : next,
          ),
        );
        await poll;
        expect(cubit.state.activeOrder, active);
        expect(store.read(), active);
        expect(store.readCompleted(), isEmpty);
        expect(cubit.state.availableOffer, isNull);
        expect((cubit.state as DriverSessionReady).isDelivering, isTrue);
        when(
          () => repository.getAvailableOrder(),
        ).thenAnswer((_) async => Success(remote));
        patch.complete(_delivered(102, finalChild: true));
        await delivering;
        final completed = active.copyWith(
          status: 'COMPLETED',
          shipments: active.numberedShipments
              .map((child) => child.completed())
              .toList(),
        );
        expect(store.readCompleted(), [completed]);
        expect(cubit.state.completedOrders, [completed]);
        expect(cubit.getOrderById('41'), completed);
        expect(
          cubit.state.activeOrder,
          next?.isInProgress == true ? next : isNull,
        );
        expect(store.read(), next?.isInProgress == true ? next : isNull);
        expect(
          cubit.state.availableOffer,
          next?.isPending == true ? next : isNull,
        );
        expect((cubit.state as DriverSessionReady).isDelivering, isFalse);
        await cubit.completeShipment(41, 102);
        expect(store.readCompleted(), [completed]);
        verify(() => repository.deliverShipment(41, 102)).called(1);
      },
    );
  }

  test(
    'late final reply after deferred terminal poll cannot save into new session',
    () async {
      final cubit = buildCubit();
      await settle();
      final response = Completer<Result<CaptainShipmentDelivery>>();
      when(
        () => repository.deliverShipment(41, 102),
      ).thenAnswer((_) => response.future);
      final delivering = cubit.completeShipment(41, 102);
      remote = null;
      await cubit.refreshNow();
      expect(cubit.state.activeOrder, isNotNull);
      storage.beginLogout();
      cubit.reset();
      await store.clear();
      await storage.clearSession();
      storage.endLogout();
      await storage.setUserRole('driver');
      final next = _order(); // Reused ID must not weaken session fencing.
      remote = next;
      cubit.ensureStarted();
      await settle();
      response.complete(_delivered(102, finalChild: true));
      await delivering;
      expect(cubit.state.activeOrder, next);
      expect(store.read(), next);
      expect(store.readCompleted(), isEmpty);
      expect(cubit.state.completedOrders, isEmpty);
      expect((cubit.state as DriverSessionReady).isDelivering, isFalse);
    },
  );

  test(
    'legacy whole-order endpoint remains and failed request retains cache',
    () async {
      remote = _order(legacy: true);
      final cubit = buildCubit();
      await settle();
      when(
        () => repository.deliverOrder(),
      ).thenAnswer((_) async => const Failure('timeout'));
      await cubit.completeActiveOrder();
      expect(cubit.state.activeOrder, remote);
      expect(store.read(), remote);
      when(
        () => repository.deliverOrder(),
      ).thenAnswer((_) async => const Success(null));
      remote = null;
      await cubit.completeActiveOrder();
      expect(cubit.state.activeOrder, isNull);
      verify(() => repository.deliverOrder()).called(2);
      verifyNever(() => repository.deliverShipment(any(), any()));
    },
  );

  test(
    'datasource sends exact PATCH without body and rejects mismatched results',
    () async {
      final api = _Api();
      final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid/api/v1'));
      when(() => api.dio).thenReturn(dio);
      Object? responseOrderId = 41;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            expect(options.method, 'PATCH');
            expect(options.path, '/order/captain/41/shipments/102/delivered');
            expect(options.data, isNull);
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'success': true,
                  'data': {
                    'orderId': responseOrderId,
                    'shipmentId': 102,
                    'status': 'IN_PROGRESS',
                  },
                },
              ),
            );
          },
        ),
      );
      final usecase = DeliverOrderUseCase(
        CaptainOrderRepositoryImpl(CaptainOrderRemoteDataSourceImpl(api)),
      );
      expect(
        await usecase.deliverShipment(41, 102),
        isA<Success<CaptainShipmentDelivery>>(),
      );
      responseOrderId = 42;
      expect(
        await usecase.deliverShipment(41, 102),
        isA<Failure<CaptainShipmentDelivery>>(),
      );
      dio.close();
    },
  );

  test(
    'failed or malformed assignment reads are not an empty assignment',
    () async {
      final api = _Api();
      final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid/api/v1'));
      when(() => api.dio).thenReturn(dio);
      var missing = false;
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            if (missing) {
              handler.reject(
                DioException(
                  requestOptions: options,
                  response: Response(requestOptions: options, statusCode: 404),
                  type: DioExceptionType.badResponse,
                ),
              );
            } else {
              handler.resolve(
                Response(
                  requestOptions: options,
                  statusCode: 200,
                  data: {
                    'success': true,
                    'data': {
                      'order': {'id': 41},
                    },
                  },
                ),
              );
            }
          },
        ),
      );
      final repository = CaptainOrderRepositoryImpl(
        CaptainOrderRemoteDataSourceImpl(api),
      );
      expect(
        await repository.getAvailableOrder(),
        isA<Failure<CaptainOrderEntity?>>(),
      );
      missing = true;
      expect(
        await repository.getAvailableOrder(),
        isA<Failure<CaptainOrderEntity?>>(),
      );
      dio.close();
    },
  );

  test(
    'failed PATCH retains snapshot until later poll confirms same-ID reassignment',
    () async {
      final cubit = buildCubit();
      await settle();
      final response = Completer<Result<CaptainShipmentDelivery>>();
      when(
        () => repository.deliverShipment(41, 102),
      ).thenAnswer((_) => response.future);
      final delivering = cubit.completeShipment(41, 102);
      remote = _order().copyWith(status: 'PENDING');
      await cubit.refreshNow();
      expect(cubit.state.activeOrder, _order());
      expect(store.read(), _order());
      response.complete(const Failure('delivery rejected'));
      await delivering;
      expect(cubit.state.activeOrder, _order());
      expect(store.read(), _order());
      expect((cubit.state as DriverSessionReady).isDelivering, isFalse);
      await cubit.refreshNow();
      expect(cubit.state.activeOrder, isNull);
      expect(cubit.state.availableOffer, remote);
      remote = _order();
      await cubit.refreshNow();
      expect(cubit.state.activeOrder, remote);
      expect(store.read(), remote);
      expect(store.readCompleted(), isEmpty);
    },
  );

  for (final dashboard in [false, true]) {
    testWidgets(
      'numbered cards and per-child actions only, dashboard=$dashboard',
      (tester) async {
        final cubit = buildCubit();
        try {
          await tester.pump();
          getIt.registerSingleton<CollectedShopsStore>(
            CollectedShopsStore(prefs),
          );
          getIt.registerSingleton<ConfirmShopCollectedUseCase>(
            ConfirmShopCollectedUseCase(repository),
          );
          getIt.registerSingleton<MarkOrderOnTheWayUseCase>(
            MarkOrderOnTheWayUseCase(repository),
          );
          await tester.pumpWidget(
            MaterialApp(
              theme: ThemeData(splashFactory: NoSplash.splashFactory),
              home: BlocProvider.value(
                value: cubit,
                child: dashboard
                    ? const Scaffold(body: DriverDashboardScreen())
                    : const ActiveOrderDetailsScreen(orderId: '41'),
              ),
            ),
          );
          expect(find.byType(CaptainShipmentsCard), findsOneWidget);
          expect(find.text('Shared pickup'), findsOneWidget);
          expect(find.text('Shared sender'), findsOneWidget);
          expect(find.text('تم التسليم للمكتب'), findsNothing);
          expect(find.text('تم التسليم للعميل'), findsNothing);
          expect(find.text('توك توك'), findsOneWidget);
          expect(find.text('وصف الشحنة'), findsNWidgets(3));
          expect(find.text('Parcel contents 2'), findsOneWidget);
          expect(find.text('ملاحظات'), findsNothing);
          final second = find.text('تأكيد تسليم الشحنة ٢');
          await tester.ensureVisible(second);
          await tester.pumpAndSettle();
          await tester.tap(second);
          await tester.pumpAndSettle();
          expect(
            find.text('هل تم تسليم الشحنة ٢ إلى Recipient 2؟'),
            findsOneWidget,
          );
          when(
            () => repository.deliverShipment(41, 102),
          ).thenAnswer((_) async => _delivered(102));
          await tester.tap(find.text('تأكيد التسليم'));
          await tester.pumpAndSettle();
          expect(cubit.state.activeOrder!.deliveredShipmentCount, 1);
          expect(find.text('تأكيد تسليم الشحنة ٢'), findsNothing);
          expect(find.text('الشحنة ٢'), findsOneWidget);
          expect(find.text('تم تسليم ١ من ٣'), findsOneWidget);
          expect(
            tester.getTopLeft(find.text('الشحنة ١')).dy,
            lessThan(tester.getTopLeft(find.text('الشحنة ٢')).dy),
          );
          expect(tester.takeException(), isNull);
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await cubit.close();
        }
      },
    );
  }

  testWidgets(
    'offer shows only count/vehicle without sender or child contact',
    (tester) async {
      remote = _order().copyWith(status: 'PENDING');
      final cubit = buildCubit();
      try {
        await tester.pump();
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider.value(
              value: cubit,
              child: const Scaffold(body: DriverDashboardScreen()),
            ),
          ),
        );
        expect(find.text('عدد الشحنات: ٣'), findsOneWidget);
        expect(find.text('المركبة: توك توك'), findsOneWidget);
        expect(find.textContaining('Recipient'), findsNothing);
        expect(find.text('Shared sender'), findsNothing);
        expect(find.text('Shared pickup'), findsNothing);
        expect(find.byType(CaptainShipmentsCard), findsNothing);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await cubit.close();
      }
    },
  );

  for (final size in [
    const Size(320, 640),
    const Size(640, 320),
    const Size(1280, 800),
  ]) {
    testWidgets('six numbered shipments remain reachable at $size, scale 2', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final json = _json(count: 6);
      for (final child in json['shipments'] as List) {
        child['receiverName'] = 'مستلم الشحنة بعنوان طويل للاختبار';
        child['receiverAddress'] = List.filled(
          8,
          'عنوان طويل مع تفاصيل الوصول',
        ).join(' ');
        child['notes'] = List.filled(12, 'تعليمات الشحنة Parcel 123').join(' ');
      }
      remote = CaptainOrderModel.fromJson(json).toEntity();
      final cubit = buildCubit();
      await tester.pump();
      getIt.registerSingleton<CollectedShopsStore>(CollectedShopsStore(prefs));
      getIt.registerSingleton<ConfirmShopCollectedUseCase>(
        ConfirmShopCollectedUseCase(repository),
      );
      getIt.registerSingleton<MarkOrderOnTheWayUseCase>(
        MarkOrderOnTheWayUseCase(repository),
      );
      for (final screen in const [
        Scaffold(body: DriverDashboardScreen()),
        ActiveOrderDetailsScreen(orderId: '41'),
        OrderCompletionScreen(orderId: '41'),
      ]) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2),
                padding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
                viewPadding: const EdgeInsets.fromLTRB(24, 24, 24, 20),
              ),
              child: Directionality(
                textDirection: TextDirection.rtl,
                child: child!,
              ),
            ),
            home: BlocProvider.value(value: cubit, child: screen),
          ),
        );
        expect(tester.takeException(), isNull);
        final last = find.text('تأكيد تسليم الشحنة ٦');
        await tester.scrollUntilVisible(last, 200, maxScrolls: 150);
        await tester.pumpAndSettle();
        expect(last.hitTestable(), findsOneWidget);
        await tester.tap(last);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.text('تراجع').hitTestable(), findsOneWidget);
        await tester.tap(find.text('تراجع'));
        await tester.pumpAndSettle();
        verifyNever(() => repository.deliverShipment(any(), any()));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      }
      await cubit.close();
    });
  }
}
