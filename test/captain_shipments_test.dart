import 'dart:async';
import 'dart:convert';

import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/api_client.dart';
import 'package:tawseel/core/network/connectivity_cubit.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/theme/app_colors.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/core/models/shipment_workflow.dart';
import 'package:tawseel/core/widgets/internal_shipment_card.dart';
import 'package:tawseel/features/customer_history/data/models/order_summary_model.dart';
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';
import 'package:tawseel/features/customer_history/domain/entities/history_order.dart';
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

class _Preferences extends Mock implements SharedPreferences {
  final SharedPreferences backing;
  _Preferences(this.backing);
  bool failHistory = false;
  bool failRemove = false;
  Completer<void>? holdHistory;
  Completer<void>? historyStarted;
  @override
  String? getString(String key) => backing.getString(key);
  @override
  bool? getBool(String key) => backing.getBool(key);
  @override
  Future<bool> setBool(String key, bool value) => backing.setBool(key, value);
  @override
  Future<bool> setString(String key, String value) async {
    if (key == 'captain_completed_orders') {
      if (failHistory) return false;
      historyStarted?.complete();
      historyStarted = null;
      await holdHistory?.future;
    }
    return backing.setString(key, value);
  }

  @override
  Future<bool> remove(String key) async {
    if (key == 'captain_active_order' && failRemove) return false;
    return backing.remove(key);
  }
}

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

Map<String, dynamic> _v2({
  String phase = 'PICKUP',
  String status = 'IN_PROGRESS',
  String fee = '30.00',
  List<String> pickups = const ['UNDECIDED', 'UNDECIDED', 'UNDECIDED'],
  List<String> statuses = const ['PENDING', 'PENDING', 'PENDING'],
}) {
  final json = _json();
  json.addAll({
    'workflowVersion': 2,
    'pickupRevision': 0,
    'phase': phase,
    'orderStatus': status,
    'status': status,
    'orderId': 41,
    'DeliveryCost': fee,
    'originalDeliveryCost': '30.00',
    'pickupFinalizedAt': phase == 'PICKUP' ? null : '2026-10-07T01:00:00Z',
    'returnsConfirmedAt': phase == 'CLOSED' && statuses.contains('CANCELLED')
        ? '2026-10-07T02:00:00Z'
        : null,
  });
  for (final child in json['shipments'] as List) {
    final index = (child['sequence'] as int) - 1;
    child.addAll({
      'pickupStatus': pickups[index],
      'pickupDecidedAt': pickups[index] == 'UNDECIDED'
          ? null
          : '2026-10-07T00:30:00Z',
      'status': statuses[index],
      'cancelReason':
          statuses[index] == 'CANCELLED' && pickups[index] == 'PICKED_UP'
          ? 'OTHER'
          : null,
      'cancelNote':
          statuses[index] == 'CANCELLED' && pickups[index] == 'PICKED_UP'
          ? 'تعذر الوصول'
          : null,
      'cancelledAt': statuses[index] == 'CANCELLED'
          ? '2026-10-07T01:30:00Z'
          : null,
      'returnedAt':
          phase == 'CLOSED' &&
              statuses[index] == 'CANCELLED' &&
              pickups[index] == 'PICKED_UP'
          ? '2026-10-07T02:00:00Z'
          : null,
    });
  }
  return json;
}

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
          'pickupStatus',
          'pickupDecidedAt',
          'cancelReason',
          'cancelNote',
          'cancelledAt',
          'returnedAt',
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
    'v2 and future workflow fields survive captain and customer caches',
    () async {
      final json = _v2(
        phase: 'CLOSED',
        status: 'COMPLETED',
        fee: '20.00',
        pickups: ['REJECTED', 'PICKED_UP', 'PICKED_UP'],
        statuses: ['CANCELLED', 'COMPLETED', 'CANCELLED'],
      );
      final captain = CaptainOrderModel.fromJson(json).toEntity();
      await store.save(captain);
      expect(store.read(), captain);
      await store.complete(isCurrentSession: () => true);
      expect(store.readCompleted().single, captain);
      expect(captain.deliveredShipmentCount, 1);
      final customer = OrderSummaryModel.fromJson({
        ...json,
        'formattedOrderId': 'TEST-41',
      }).toEntity();
      expect(
        RemoteOrderSummary.fromJson(jsonDecode(jsonEncode(customer.toJson()))),
        customer,
      );
      final history = customer.toHistoryOrder();
      expect(history.status, 'اكتمل');
      expect(
        HistoryOrder.fromJson(jsonDecode(jsonEncode(history.toJson()))),
        history,
      );
      final details = history.details as ShippingOrderDetails;
      expect(details.workflow, captain.workflow);
      expect(
        details.shipments.map(
          (s) => s.outcome.label(
            s.status,
            workflow: details.workflow,
            parentStatus: details.parentStatus,
          ),
        ),
        ['لم يتم استلامها من الراسل', 'تم التوصيل', 'ملغاة، تم إرجاعها للراسل'],
      );
      expect(details.shipments.last.outcome.cancelNote, 'تعذر الوصول');
      final future = CaptainOrderModel.fromJson({
        ...json,
        'workflowVersion': 3,
      }).toEntity();
      await store.save(future);
      expect(store.read()!.workflow.isKnown, isFalse);
      expect(_order().workflow.isLegacy, isTrue);
    },
  );

  test(
    'v2 pickup edits are saved, mixed closure waits for returns and keeps server fees',
    () async {
      remote = CaptainOrderModel.fromJson(_v2()).toEntity();
      final cubit = buildCubit();
      await settle();
      await cubit.updateShipmentWorkflow(41, ShipmentAction.finalizePickup);
      await cubit.completeShipment(41, 101);
      verifyNever(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.finalizePickup,
          expectedPickupRevision: 0,
        ),
      );
      final pickups = ['REJECTED', 'PICKED_UP', 'PICKED_UP'];
      for (final decision in ['PICKED_UP', 'REJECTED']) {
        when(
          () => repository.updateShipmentWorkflow(
            41,
            ShipmentAction.pickup,
            shipmentId: 101,
            pickupStatus: decision,
            expectedPickupRevision: 0,
          ),
        ).thenAnswer(
          (_) async => Success(
            CaptainWorkflowUpdate.fromJson({
              ..._v2(pickups: [decision, 'PICKED_UP', 'PICKED_UP']),
              'shipmentId': 101,
            }),
          ),
        );
        await cubit.updateShipmentWorkflow(
          41,
          ShipmentAction.pickup,
          shipmentId: 101,
          pickupStatus: decision,
        );
        expect(store.read()!.shipments.first.outcome.pickupStatus, decision);
        expect(cubit.state.activeOrder!.deliveryCost, 30);
      }
      when(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.finalizePickup,
          expectedPickupRevision: 0,
        ),
      ).thenAnswer(
        (_) async => Success(
          CaptainWorkflowUpdate.fromJson(
            _v2(phase: 'DELIVERY', pickups: pickups, fee: '20.00'),
          ),
        ),
      );
      await cubit.updateShipmentWorkflow(41, ShipmentAction.finalizePickup);
      expect(cubit.state.activeOrder!.deliveryCost, 20);
      expect(cubit.state.activeOrder!.workflow.originalDeliveryCost, '30.00');
      await cubit.completeShipment(41, 101);
      verifyNever(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.deliver,
          shipmentId: 101,
        ),
      );
      when(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.deliver,
          shipmentId: 102,
        ),
      ).thenAnswer(
        (_) async => Success(
          CaptainWorkflowUpdate.fromJson({
            ..._v2(
              phase: 'DELIVERY',
              pickups: pickups,
              fee: '20.00',
              statuses: ['PENDING', 'COMPLETED', 'PENDING'],
            ),
            'shipmentId': 102,
          }),
        ),
      );
      await cubit.completeShipment(41, 102);
      when(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.cancel,
          shipmentId: 103,
          reason: 'OTHER',
          note: 'تعذر الوصول',
        ),
      ).thenAnswer(
        (_) async => Success(
          CaptainWorkflowUpdate.fromJson({
            ..._v2(
              phase: 'RETURNS',
              pickups: pickups,
              fee: '20.00',
              statuses: ['PENDING', 'COMPLETED', 'CANCELLED'],
            ),
            'shipmentId': 103,
          }),
        ),
      );
      await cubit.updateShipmentWorkflow(
        41,
        ShipmentAction.cancel,
        shipmentId: 103,
        reason: 'OTHER',
        note: '  تعذر الوصول  ',
      );
      expect(cubit.state.activeOrder!.workflow.phase, 'RETURNS');
      expect(cubit.state.activeOrder!.status, 'IN_PROGRESS');
      expect(cubit.state.activeOrder!.senderAddress, 'Shared pickup');
      expect(cubit.state.isAvailable, isFalse);
      expect(store.readCompleted(), isEmpty);
      remote = null;
      when(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.confirmReturns,
        ),
      ).thenAnswer(
        (_) async => Success(
          CaptainWorkflowUpdate.fromJson(
            _v2(
              phase: 'CLOSED',
              status: 'COMPLETED',
              fee: '20.00',
              pickups: pickups,
              statuses: ['PENDING', 'COMPLETED', 'CANCELLED'],
            ),
          ),
        ),
      );
      await cubit.updateShipmentWorkflow(41, ShipmentAction.confirmReturns);
      expect(cubit.state.activeOrder, isNull);
      final archived = store.readCompleted().single;
      expect(archived.deliveredShipmentCount, 1);
      expect(archived.shipments.last.outcome.returnedAt, isNotNull);
      expect(archived.deliveryCost, 20);
    },
  );

  for (final allRejected in [true, false]) {
    test(
      'v2 zero pickup vs all cancelled preserve authoritative terminal fee: rejected=$allRejected',
      () async {
        final pickups = List.filled(3, allRejected ? 'REJECTED' : 'PICKED_UP');
        remote = CaptainOrderModel.fromJson(
          _v2(
            phase: allRejected ? 'PICKUP' : 'RETURNS',
            pickups: pickups,
            statuses: List.filled(3, allRejected ? 'PENDING' : 'CANCELLED'),
          ),
        ).toEntity();
        final cubit = buildCubit();
        await settle();
        final action = allRejected
            ? ShipmentAction.finalizePickup
            : ShipmentAction.confirmReturns;
        when(
          () => repository.updateShipmentWorkflow(
            41,
            action,
            expectedPickupRevision: allRejected ? 0 : null,
          ),
        ).thenAnswer(
          (_) async => Success(
            CaptainWorkflowUpdate.fromJson(
              _v2(
                phase: 'CLOSED',
                status: allRejected ? 'CANCELLED' : 'COMPLETED',
                fee: allRejected ? '0.00' : '30.00',
                pickups: pickups,
                statuses: List.filled(3, 'CANCELLED'),
              ),
            ),
          ),
        );
        remote = null;
        await cubit.updateShipmentWorkflow(41, action);
        expect(cubit.state.activeOrder, isNull);
        final archived = store.readCompleted().single;
        expect(archived.deliveryCost, allRejected ? 0 : 30);
        expect(archived.deliveredShipmentCount, 0);
        expect(archived.status, allRejected ? 'CANCELLED' : 'COMPLETED');
      },
    );
  }

  test(
    'v2 stale reads, busy requests and session changes cannot overwrite snapshots',
    () async {
      remote = CaptainOrderModel.fromJson(_v2()).toEntity();
      final cubit = buildCubit();
      await settle();
      final read = Completer<Result<CaptainOrderEntity?>>();
      final started = Completer<void>();
      when(() => repository.getAvailableOrder()).thenAnswer((_) {
        started.complete();
        return read.future;
      });
      final poll = cubit.refreshNow();
      await started.future;
      final response = Completer<Result<CaptainWorkflowUpdate>>();
      when(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.pickup,
          shipmentId: 101,
          pickupStatus: 'PICKED_UP',
          expectedPickupRevision: 0,
        ),
      ).thenAnswer((_) => response.future);
      final action = cubit.updateShipmentWorkflow(
        41,
        ShipmentAction.pickup,
        shipmentId: 101,
        pickupStatus: 'PICKED_UP',
      );
      await cubit.updateShipmentWorkflow(
        41,
        ShipmentAction.pickup,
        shipmentId: 101,
        pickupStatus: 'PICKED_UP',
      );
      response.complete(
        Success(
          CaptainWorkflowUpdate.fromJson({
            ..._v2(pickups: ['PICKED_UP', 'UNDECIDED', 'UNDECIDED']),
            'shipmentId': 101,
          }),
        ),
      );
      await action;
      read.complete(Success(remote));
      await poll;
      expect(store.read()!.shipments.first.outcome.pickupStatus, 'PICKED_UP');
      verify(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.pickup,
          shipmentId: 101,
          pickupStatus: 'PICKED_UP',
          expectedPickupRevision: 0,
        ),
      ).called(1);
      final late = Completer<Result<CaptainWorkflowUpdate>>();
      when(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.pickup,
          shipmentId: 101,
          pickupStatus: 'REJECTED',
          expectedPickupRevision: 0,
        ),
      ).thenAnswer((_) => late.future);
      final oldAction = cubit.updateShipmentWorkflow(
        41,
        ShipmentAction.pickup,
        shipmentId: 101,
        pickupStatus: 'REJECTED',
      );
      storage.beginLogout();
      cubit.reset();
      await store.clear();
      await storage.clearSession();
      storage.endLogout();
      await storage.setUserRole('driver');
      when(
        () => repository.getAvailableOrder(),
      ).thenAnswer((_) async => Success(remote));
      cubit.ensureStarted();
      await settle();
      late.complete(
        Success(
          CaptainWorkflowUpdate.fromJson({
            ..._v2(pickups: ['REJECTED', 'UNDECIDED', 'UNDECIDED']),
            'shipmentId': 101,
          }),
        ),
      );
      await oldAction;
      expect(store.read(), remote);
      expect((cubit.state as DriverSessionReady).isDelivering, isFalse);
    },
  );

  test(
    'v2 last picked-up delivery auto-closes without another end action',
    () async {
      final pickups = ['REJECTED', 'PICKED_UP', 'PICKED_UP'];
      remote = CaptainOrderModel.fromJson(
        _v2(
          phase: 'DELIVERY',
          pickups: pickups,
          statuses: ['CANCELLED', 'COMPLETED', 'PENDING'],
          fee: '20.00',
        ),
      ).toEntity();
      final cubit = buildCubit();
      await settle();
      when(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.deliver,
          shipmentId: 103,
        ),
      ).thenAnswer(
        (_) async => Success(
          CaptainWorkflowUpdate.fromJson({
            ..._v2(
              phase: 'CLOSED',
              status: 'COMPLETED',
              pickups: pickups,
              statuses: ['CANCELLED', 'COMPLETED', 'COMPLETED'],
              fee: '20.00',
            ),
            'shipmentId': 103,
          }),
        ),
      );
      remote = null;
      await cubit.completeShipment(41, 103);
      expect(cubit.state.activeOrder, isNull);
      expect(store.readCompleted().single.deliveredShipmentCount, 2);
      expect(
        store.readCompleted().single.shipments.first.outcome.pickupStatus,
        'REJECTED',
      );
      verifyNever(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.confirmReturns,
        ),
      );
    },
  );

  for (final nextAssignment in [false, true]) {
    test(
      'lost terminal reply survives restart with GET returning next=$nextAssignment, retry archives old order',
      () async {
        remote = CaptainOrderModel.fromJson(
          _v2(
            phase: 'RETURNS',
            pickups: List.filled(3, 'PICKED_UP'),
            statuses: List.filled(3, 'CANCELLED'),
          ),
        ).toEntity();
        final cubit = buildCubit();
        await settle();
        final original = remote;
        remote = nextAssignment
            ? CaptainOrderModel.fromJson({..._json(), 'id': 42}).toEntity()
            : null;
        when(
          () => repository.updateShipmentWorkflow(
            41,
            ShipmentAction.confirmReturns,
          ),
        ).thenAnswer((_) async => const Failure('timeout'));
        await cubit.updateShipmentWorkflow(41, ShipmentAction.confirmReturns);
        expect(cubit.state.activeOrder, original);
        expect(store.readCompleted(), isEmpty);
        verify(() => repository.getAvailableOrder()).called(2);
        await cubit.close();
        final restarted = buildCubit();
        await settle();
        expect(restarted.state.activeOrder, original);
        expect(store.readCompleted(), isEmpty);
        final terminal = _v2(
          phase: 'CLOSED',
          status: 'COMPLETED',
          pickups: List.filled(3, 'PICKED_UP'),
          statuses: List.filled(3, 'CANCELLED'),
        );
        when(
          () => repository.updateShipmentWorkflow(
            41,
            ShipmentAction.confirmReturns,
          ),
        ).thenAnswer(
          (_) async => Success(CaptainWorkflowUpdate.fromJson(terminal)),
        );
        await restarted.updateShipmentWorkflow(
          41,
          ShipmentAction.confirmReturns,
        );
        expect(restarted.state.activeOrder, remote);
        expect(store.readCompleted().single.deliveredShipmentCount, 0);
        expect(store.readCompleted().single.id, 41);
        expect(store.readCompleted().single.isConfirmedTerminal, isTrue);
      },
    );
  }

  for (final failRemove in [false, true]) {
    test(
      'terminal cache restart retries local archive before assignment; removeFailure=$failRemove',
      () async {
        final terminal = CaptainOrderModel.fromJson(
          _v2(
            phase: 'CLOSED',
            status: 'COMPLETED',
            pickups: List.filled(3, 'PICKED_UP'),
            statuses: List.filled(3, 'CANCELLED'),
          ),
        ).toEntity();
        final flaky = _Preferences(prefs)
          ..failHistory = !failRemove
          ..failRemove = failRemove;
        store = ActiveOrderStore(flaky);
        await store.save(terminal);
        remote = CaptainOrderModel.fromJson({..._json(), 'id': 42}).toEntity();
        final cubit = buildCubit();
        await settle();
        expect(cubit.state.activeOrder, terminal);
        verifyNever(() => repository.getAvailableOrder());
        expect(cubit.state.isAvailable, isFalse);
        expect(store.read(), terminal);
        expect(store.readCompleted().length, failRemove ? 1 : 0);
        await cubit.close();
        flaky.failHistory = false;
        flaky.failRemove = false;
        final restarted = buildCubit();
        await settle();
        expect(store.readCompleted(), [terminal]);
        expect(restarted.state.activeOrder, remote);
        expect(store.read(), remote);
      },
    );
  }

  test(
    'archive write failure after server success retains terminal state and refresh retries locally',
    () async {
      remote = CaptainOrderModel.fromJson(
        _v2(
          phase: 'RETURNS',
          pickups: List.filled(3, 'PICKED_UP'),
          statuses: List.filled(3, 'CANCELLED'),
        ),
      ).toEntity();
      final flaky = _Preferences(prefs)..failHistory = true;
      store = ActiveOrderStore(flaky);
      final cubit = buildCubit();
      await settle();
      final terminal = _v2(
        phase: 'CLOSED',
        status: 'COMPLETED',
        pickups: List.filled(3, 'PICKED_UP'),
        statuses: List.filled(3, 'CANCELLED'),
      );
      when(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.confirmReturns,
        ),
      ).thenAnswer(
        (_) async => Success(CaptainWorkflowUpdate.fromJson(terminal)),
      );
      remote = null;
      await cubit.updateShipmentWorkflow(41, ShipmentAction.confirmReturns);
      expect(cubit.state.activeOrder!.isConfirmedTerminal, isTrue);
      expect(store.read()!.isConfirmedTerminal, isTrue);
      expect(store.readCompleted(), isEmpty);
      flaky.failHistory = false;
      await cubit.refreshNow();
      expect(cubit.state.activeOrder, isNull);
      expect(store.readCompleted().single.deliveredShipmentCount, 0);
      verify(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.confirmReturns,
        ),
      ).called(1);
    },
  );

  test(
    'logout queues cleanup after pending archival and cannot erase new-account assignment',
    () async {
      final terminal = CaptainOrderModel.fromJson(
        _v2(
          phase: 'CLOSED',
          status: 'CANCELLED',
          pickups: List.filled(3, 'REJECTED'),
          statuses: List.filled(3, 'CANCELLED'),
          fee: '0.00',
        ),
      ).toEntity();
      final held = Completer<void>();
      final started = Completer<void>();
      final delayed = _Preferences(prefs)
        ..holdHistory = held
        ..historyStarted = started;
      store = ActiveOrderStore(delayed);
      await store.save(terminal);
      final cubit = buildCubit();
      await started.future;
      storage.beginLogout();
      cubit.reset();
      final cleanup = store.clear();
      await storage.clearSession();
      storage.endLogout();
      await storage.setUserRole('driver');
      final next = _order();
      final saveNext = store.save(next);
      held.complete();
      await cleanup;
      await saveNext;
      await settle();
      expect(store.read(), next);
      expect(store.readCompleted(), isEmpty);
      expect(cubit.state, isA<DriverSessionInitial>());
    },
  );

  test(
    'v2 malformed identity, unknown workflow and invalid cancel notes fail safe',
    () async {
      final json = _v2(phase: 'DELIVERY', pickups: List.filled(3, 'PICKED_UP'));
      remote = CaptainOrderModel.fromJson(json).toEntity();
      final cubit = buildCubit();
      await settle();
      for (final note in ['', '   ', List.filled(301, 'a').join()]) {
        await cubit.updateShipmentWorkflow(
          41,
          ShipmentAction.cancel,
          shipmentId: 101,
          reason: 'OTHER',
          note: note,
        );
      }
      verifyNever(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.cancel,
          shipmentId: 101,
          reason: 'OTHER',
          note: any(named: 'note'),
        ),
      );
      final bad = _v2(phase: 'DELIVERY', pickups: List.filled(3, 'PICKED_UP'));
      (bad['shipments'] as List).first['id'] = 999;
      when(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.deliver,
          shipmentId: 101,
        ),
      ).thenAnswer(
        (_) async => Success(
          CaptainWorkflowUpdate.fromJson({...bad, 'shipmentId': 101}),
        ),
      );
      await cubit.completeShipment(41, 101);
      expect(store.read(), remote);
      for (final future in [
        {...json, 'workflowVersion': 3},
        {...json, 'phase': 'FUTURE'},
      ]) {
        remote = CaptainOrderModel.fromJson(future).toEntity();
        await cubit.refreshNow();
        await cubit.completeShipment(41, 102);
        await cubit.completeActiveOrder();
      }
      verifyNever(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.deliver,
          shipmentId: 102,
        ),
      );
      verifyNever(() => repository.deliverOrder());
    },
  );

  test(
    'pickup revision is snapshotted, conflict refreshes without silent retry, replay uses server revision',
    () async {
      remote = CaptainOrderModel.fromJson({
        ..._v2(),
        'pickupRevision': 7,
      }).toEntity();
      final cubit = buildCubit();
      await settle();
      expect(store.read()!.workflow.pickupRevision, 7);
      when(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.pickup,
          shipmentId: 101,
          pickupStatus: 'PICKED_UP',
          expectedPickupRevision: 7,
        ),
      ).thenAnswer((_) async => const Failure('conflict 409'));
      remote = CaptainOrderModel.fromJson({
        ..._v2(pickups: List.filled(3, 'REJECTED')),
        'pickupRevision': 8,
      }).toEntity();
      await cubit.updateShipmentWorkflow(
        41,
        ShipmentAction.pickup,
        shipmentId: 101,
        pickupStatus: 'PICKED_UP',
      );
      expect(store.read()!.workflow.pickupRevision, 8);
      verify(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.pickup,
          shipmentId: 101,
          pickupStatus: 'PICKED_UP',
          expectedPickupRevision: 7,
        ),
      ).called(1);
      verifyNever(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.pickup,
          shipmentId: 101,
          pickupStatus: 'PICKED_UP',
          expectedPickupRevision: 8,
        ),
      );
      when(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.finalizePickup,
          expectedPickupRevision: 8,
        ),
      ).thenAnswer((_) async => const Failure('conflict 409'));
      remote = CaptainOrderModel.fromJson({
        ..._v2(pickups: List.filled(3, 'PICKED_UP')),
        'pickupRevision': 11,
      }).toEntity();
      await cubit.updateShipmentWorkflow(41, ShipmentAction.finalizePickup);
      expect(store.read()!.workflow.pickupRevision, 11);
      verifyNever(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.finalizePickup,
          expectedPickupRevision: 11,
        ),
      );
      // Same-value replay returns the latest revision unchanged, not +1 locally.
      when(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.pickup,
          shipmentId: 101,
          pickupStatus: 'PICKED_UP',
          expectedPickupRevision: 11,
        ),
      ).thenAnswer(
        (_) async => Success(
          CaptainWorkflowUpdate.fromJson({
            ..._v2(pickups: List.filled(3, 'PICKED_UP')),
            'pickupRevision': 11,
            'shipmentId': 101,
          }),
        ),
      );
      await cubit.updateShipmentWorkflow(
        41,
        ShipmentAction.pickup,
        shipmentId: 101,
        pickupStatus: 'PICKED_UP',
      );
      expect(store.read()!.workflow.pickupRevision, 11);
      expect(
        CaptainOrderModel.fromJson(_json()).toEntity().workflow.pickupRevision,
        0,
      );
      when(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.pickup,
          shipmentId: 101,
          pickupStatus: 'REJECTED',
          expectedPickupRevision: 11,
        ),
      ).thenAnswer(
        (_) async => Success(
          CaptainWorkflowUpdate.fromJson({
            ..._v2(pickups: ['REJECTED', 'PICKED_UP', 'PICKED_UP']),
            'pickupRevision': 12,
            'shipmentId': 101,
          }),
        ),
      );
      await cubit.updateShipmentWorkflow(
        41,
        ShipmentAction.pickup,
        shipmentId: 101,
        pickupStatus: 'REJECTED',
      );
      expect(store.read()!.workflow.pickupRevision, 12);
    },
  );

  test(
    'shipment labels distinguish legacy undecided and cancellation before pickup',
    () {
      const undecided = ShipmentOutcome(pickupStatus: 'UNDECIDED');
      const legacy = ShipmentWorkflow(version: 1);
      const v2 = ShipmentWorkflow(version: 2, phase: 'CLOSED');
      expect(
        undecided.label(
          'PENDING',
          workflow: legacy,
          parentStatus: 'IN_PROGRESS',
        ),
        'في انتظار التوصيل',
      );
      expect(
        undecided.label(
          'COMPLETED',
          workflow: legacy,
          parentStatus: 'COMPLETED',
        ),
        'تم التوصيل',
      );
      expect(
        undecided.label('PENDING', workflow: v2, parentStatus: 'CANCELLED'),
        'ملغاة قبل الاستلام من الراسل',
      );
      expect(
        undecided.label('CANCELLED', workflow: v2, parentStatus: 'CANCELLED'),
        'ملغاة قبل الاستلام من الراسل',
      );
      final customer = OrderSummaryModel.fromJson({
        ..._v2(status: 'CANCELLED', phase: 'CLOSED'),
        'formattedOrderId': 'TEST-41',
      }).toEntity();
      final restored = ShippingOrderDetails.fromJson(
        (customer.toHistoryOrder().details as ShippingOrderDetails).toJson(),
      );
      expect(restored.parentStatus, 'CANCELLED');
      expect(
        restored.shipments.first.outcome.label(
          restored.shipments.first.status,
          workflow: restored.workflow,
          parentStatus: restored.parentStatus,
        ),
        'ملغاة قبل الاستلام من الراسل',
      );
    },
  );

  test(
    'v2 sends exact routes, methods, bodies and merges only authoritative fields',
    () async {
      final api = _Api();
      final dio = Dio(BaseOptions(baseUrl: 'https://example.invalid/api/v1'));
      when(() => api.dio).thenReturn(dio);
      final requests = <RequestOptions>[];
      dio.interceptors.add(
        InterceptorsWrapper(
          onRequest: (options, handler) {
            requests.add(options);
            final childAction = options.path.contains('/shipments/');
            handler.resolve(
              Response(
                requestOptions: options,
                statusCode: 200,
                data: {
                  'success': true,
                  'data': {..._v2(), if (childAction) 'shipmentId': 101},
                },
              ),
            );
          },
        ),
      );
      final source = CaptainOrderRemoteDataSourceImpl(api);
      await source.updateShipmentWorkflow(
        41,
        ShipmentAction.pickup,
        shipmentId: 101,
        pickupStatus: 'REJECTED',
        expectedPickupRevision: 0,
      );
      await source.updateShipmentWorkflow(
        41,
        ShipmentAction.finalizePickup,
        expectedPickupRevision: 0,
      );
      await source.updateShipmentWorkflow(
        41,
        ShipmentAction.deliver,
        shipmentId: 101,
      );
      await source.updateShipmentWorkflow(
        41,
        ShipmentAction.cancel,
        shipmentId: 101,
        reason: 'OTHER',
        note: '  note  ',
      );
      await source.updateShipmentWorkflow(41, ShipmentAction.confirmReturns);
      expect(requests.map((r) => r.method), [
        'PATCH',
        'POST',
        'PATCH',
        'PATCH',
        'POST',
      ]);
      expect(requests.map((r) => r.path), [
        '/order/captain/41/shipments/101/pickup',
        '/order/captain/41/pickup/finalize',
        '/order/captain/41/shipments/101/delivered',
        '/order/captain/41/shipments/101/cancelled',
        '/order/captain/41/returns/confirm',
      ]);
      expect(requests.map((r) => r.data), [
        {'pickupStatus': 'REJECTED', 'expectedPickupRevision': 0},
        {'expectedPickupRevision': 0},
        null,
        {'reason': 'OTHER', 'note': 'note'},
        null,
      ]);
      dio.close();
    },
  );

  testWidgets(
    'v2 pickup, cancellation validation, returns and customer outcomes render',
    (tester) async {
      remote = CaptainOrderModel.fromJson(_v2()).toEntity();
      final cubit = buildCubit();
      await tester.pump();
      Future<void> render() async {
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(splashFactory: NoSplash.splashFactory),
            home: BlocProvider.value(
              value: cubit,
              child: Scaffold(
                body: SingleChildScrollView(
                  child: CaptainShipmentsCard(order: cubit.state.activeOrder!),
                ),
              ),
            ),
          ),
        );
      }

      await render();
      expect(find.text('استلام'), findsNWidgets(3));
      expect(find.text('تم'), findsNothing);
      final finalize = tester.widget<ElevatedButton>(
        find.widgetWithText(ElevatedButton, 'تم، الخروج للتوصيل'),
      );
      expect(finalize.onPressed, isNull);
      remote = CaptainOrderModel.fromJson(
        _v2(phase: 'DELIVERY', pickups: ['REJECTED', 'PICKED_UP', 'PICKED_UP']),
      ).toEntity();
      await cubit.refreshNow();
      await render();
      expect(find.text('شحن داخلي'), findsOneWidget);
      expect(find.text('سعر التوصيل الأصلي'), findsNothing);
      expect(find.text('سعر التوصيل'), findsOneWidget);
      expect(find.text('لم يتم استلامها من الراسل'), findsOneWidget);
      final cancel = find.descendant(
        of: find.byKey(const ValueKey('captain-shipment-102')),
        matching: find.widgetWithText(ElevatedButton, 'إلغاء'),
      );
      await tester.ensureVisible(cancel);
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(find.byType(TextFormField), findsNothing);
      final confirmCancel = find.widgetWithText(ElevatedButton, 'تأكيد');
      expect(
        tester
            .widget<ElevatedButton>(confirmCancel)
            .style!
            .backgroundColor!
            .resolve({}),
        AppColors.error,
      );
      await tester.tap(confirmCancel);
      await tester.pumpAndSettle();
      expect(find.text('اختر سبب الإلغاء'), findsOneWidget);
      await tester.tap(find.byType(DropdownButtonFormField<String>));
      await tester.pumpAndSettle();
      expect(find.text('سبب آخر'), findsNothing);
      await tester.tap(find.text('لا يوجد رد').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('تراجع'));
      await tester.pumpAndSettle();
      remote = CaptainOrderModel.fromJson(
        _v2(
          phase: 'RETURNS',
          pickups: ['REJECTED', 'PICKED_UP', 'PICKED_UP'],
          statuses: ['PENDING', 'COMPLETED', 'CANCELLED'],
        ),
      ).toEntity();
      await cubit.refreshNow();
      await render();
      expect(find.widgetWithText(ElevatedButton, 'تم'), findsOneWidget);
      expect(find.text('عنوان الإرجاع الأصلي'), findsOneWidget);
      expect(
        find.descendant(
          of: find.byKey(const ValueKey('captain-shipment-103')),
          matching: find.text('تم'),
        ),
        findsNothing,
      );
      final cancelledCard = tester.widget<Container>(
        find.byKey(const ValueKey('captain-shipment-103')),
      );
      expect(
        ((cancelledCard.decoration! as BoxDecoration).border! as Border)
            .top
            .color,
        AppColors.error,
      );
      final customer = OrderSummaryModel.fromJson({
        ..._v2(
          phase: 'RETURNS',
          pickups: ['REJECTED', 'PICKED_UP', 'PICKED_UP'],
          statuses: ['PENDING', 'COMPLETED', 'CANCELLED'],
        ),
        'formattedOrderId': 'TEST-41',
      }).toEntity();
      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: SingleChildScrollView(
              child: Column(
                children: [
                  for (final child in customer.shipments)
                    InternalShipmentCard(
                      shipment: child,
                      workflow: customer.workflow,
                      parentStatus: customer.status,
                    ),
                ],
              ),
            ),
          ),
        ),
      );
      expect(find.text('ملغاة، في انتظار الإرجاع للراسل'), findsOneWidget);
      expect(find.text('لم يتم استلامها من الراسل'), findsOneWidget);
      expect(find.text('تم التوصيل'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
      await cubit.close();
    },
  );

  testWidgets(
    'a pickup revision change while confirmation is open requires explicit reconfirmation',
    (tester) async {
      remote = CaptainOrderModel.fromJson({
        ..._v2(pickups: List.filled(3, 'PICKED_UP')),
        'pickupRevision': 4,
      }).toEntity();
      final cubit = buildCubit();
      try {
        await tester.pump();
        await tester.pumpWidget(
          MaterialApp(
            theme: ThemeData(splashFactory: NoSplash.splashFactory),
            home: BlocProvider.value(
              value: cubit,
              child: Scaffold(
                body: SingleChildScrollView(
                  child: CaptainShipmentsCard(order: cubit.state.activeOrder!),
                ),
              ),
            ),
          ),
        );
        final button = find.text('تم، الخروج للتوصيل');
        await tester.ensureVisible(button);
        await tester.tap(button);
        await tester.pumpAndSettle();
        remote = CaptainOrderModel.fromJson({
          ..._v2(pickups: List.filled(3, 'REJECTED')),
          'pickupRevision': 5,
        }).toEntity();
        await cubit.refreshNow();
        await tester.tap(find.text('تأكيد والخروج للتوصيل'));
        await tester.pumpAndSettle();
        expect(
          find.text('تغيرت قرارات الاستلام. راجع الشحنات وأكد من جديد.'),
          findsOneWidget,
        );
        verifyNever(
          () => repository.updateShipmentWorkflow(
            41,
            ShipmentAction.finalizePickup,
            expectedPickupRevision: any(named: 'expectedPickupRevision'),
          ),
        );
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
    testWidgets(
      'v2 final confirmations stay reachable at $size with large text',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        remote = CaptainOrderModel.fromJson(
          _v2(pickups: List.filled(3, 'REJECTED')),
        ).toEntity();
        getIt.registerSingleton<CollectedShopsStore>(
          CollectedShopsStore(prefs),
        );
        getIt.registerSingleton<ConfirmShopCollectedUseCase>(
          ConfirmShopCollectedUseCase(repository),
        );
        getIt.registerSingleton<MarkOrderOnTheWayUseCase>(
          MarkOrderOnTheWayUseCase(repository),
        );
        final cubit = buildCubit();
        try {
          await tester.pump();
          for (final returns in [false, true]) {
            if (returns) {
              remote = CaptainOrderModel.fromJson(
                _v2(
                  phase: 'RETURNS',
                  pickups: List.filled(3, 'PICKED_UP'),
                  statuses: List.filled(3, 'CANCELLED'),
                ),
              ).toEntity();
              await cubit.refreshNow();
            }
            await tester.pumpWidget(
              MaterialApp(
                theme: AppTheme.lightTheme.copyWith(
                  splashFactory: NoSplash.splashFactory,
                ),
                builder: (context, child) => MediaQuery(
                  data: MediaQuery.of(
                    context,
                  ).copyWith(textScaler: const TextScaler.linear(2)),
                  child: Directionality(
                    textDirection: TextDirection.rtl,
                    child: child!,
                  ),
                ),
                home: BlocProvider.value(
                  value: cubit,
                  child: returns
                      ? const OrderCompletionScreen(orderId: '41')
                      : const ActiveOrderDetailsScreen(orderId: '41'),
                ),
              ),
            );
            final button = find.text(returns ? 'إنهاء' : 'تم، الخروج للتوصيل');
            await tester.scrollUntilVisible(button, 300, maxScrolls: 150);
            await tester.pumpAndSettle();
            if (returns) {
              expect(button.hitTestable(), findsOneWidget);
              expect(find.byType(AlertDialog), findsNothing);
              expect(find.text('إجمالي التحصيل'), findsOneWidget);
              expect(find.text('تحصيل الشحنات المسلّمة'), findsOneWidget);
              expect(find.text('0.00 ج.م'), findsOneWidget);
              expect(find.text('30.00 ج.م'), findsNWidgets(2));
              expect(
                find.text(
                  'بالضغط على «إنهاء» تؤكد إرجاع كل الشحنات الملغاة إلى الراسل في عنوانه الأصلي:',
                ),
                findsOneWidget,
              );
              expect(find.text('Shared sender'), findsOneWidget);
              expect(find.text('Shared pickup'), findsOneWidget);
              verifyNever(
                () => repository.updateShipmentWorkflow(
                  41,
                  ShipmentAction.confirmReturns,
                ),
              );
            } else {
              await tester.tap(button);
              await tester.pumpAndSettle();
              expect(find.byType(AlertDialog), findsOneWidget);
              final confirm = find.text('تأكيد والخروج للتوصيل');
              await tester.ensureVisible(confirm);
              await tester.pumpAndSettle();
              expect(confirm.hitTestable(), findsOneWidget);
              await tester.ensureVisible(find.text('تراجع'));
              await tester.tap(find.text('تراجع'));
              await tester.pumpAndSettle();
            }
            expect(store.readCompleted(), isEmpty);
            expect(tester.takeException(), isNull);
            await tester.pumpWidget(const SizedBox.shrink());
          }
        } finally {
          await tester.pumpWidget(const SizedBox.shrink());
          await cubit.close();
        }
      },
    );
  }

  for (final scenario in [
    (
      name: 'mixed outcomes',
      status: 'COMPLETED',
      pickups: ['REJECTED', 'PICKED_UP', 'PICKED_UP'],
      statuses: ['CANCELLED', 'COMPLETED', 'CANCELLED'],
      fee: '20.00',
      collection: '20.50',
      total: '40.50',
    ),
    (
      name: 'all returned with retained fee',
      status: 'CANCELLED',
      pickups: List.filled(3, 'PICKED_UP'),
      statuses: List.filled(3, 'CANCELLED'),
      fee: '30.00',
      collection: '0.00',
      total: '30.00',
    ),
    (
      name: 'all rejected with zero fee',
      status: 'CANCELLED',
      pickups: List.filled(3, 'REJECTED'),
      statuses: List.filled(3, 'CANCELLED'),
      fee: '0.00',
      collection: '0.00',
      total: '0.00',
    ),
  ]) {
    testWidgets('archived v2 summary: ${scenario.name}', (tester) async {
      final order = CaptainOrderModel.fromJson(
        _v2(
          phase: 'CLOSED',
          status: scenario.status,
          pickups: scenario.pickups,
          statuses: scenario.statuses,
          fee: scenario.fee,
        ),
      ).toEntity();
      await store.complete(order: order, isCurrentSession: () => true);
      remote = null;
      final cubit = buildCubit();
      try {
        await tester.pump();
        expect(cubit.state.activeOrder, isNull);
        expect(cubit.state.completedOrders.single, order);
        expect(order.isConfirmedTerminal, isTrue);
        await tester.pumpWidget(
          MaterialApp(
            home: BlocProvider.value(
              value: cubit,
              child: const OrderCompletionScreen(orderId: '41'),
            ),
          ),
        );
        expect(find.text('إجمالي التحصيل'), findsOneWidget);
        expect(find.text('تحصيل الشحنات المسلّمة'), findsOneWidget);
        expect(find.text('سعر التوصيل'), findsOneWidget);
        expect(
          tester
              .widgetList<Text>(find.textContaining(' ج.م'))
              .map((text) => text.data),
          [
            '${scenario.total} ج.م',
            '${scenario.collection} ج.م',
            '${scenario.fee} ج.م',
          ],
        );
        expect(find.text(order.shipmentProgress), findsOneWidget);
        expect(find.byType(CaptainShipmentsCard), findsNothing);
        expect(find.text('توصيل الطلب'), findsNothing);
        expect(
          find.text('تعذر حساب الإجمالي من البيانات المحفوظة'),
          findsNothing,
        );
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        await cubit.close();
      }
    });
  }

  for (final outcome in [
    'success',
    'request failure',
    'archive failure',
    'back during request',
  ]) {
    testWidgets('returns summary precedes confirmation: $outcome', (
      tester,
    ) async {
      final pickups = ['REJECTED', 'PICKED_UP', 'PICKED_UP'];
      final statuses = ['CANCELLED', 'COMPLETED', 'CANCELLED'];
      remote = CaptainOrderModel.fromJson(
        _v2(
          phase: 'RETURNS',
          pickups: pickups,
          statuses: statuses,
          fee: '20.00',
        ),
      ).toEntity();
      final original = remote;
      final flaky = _Preferences(prefs)
        ..failHistory = outcome == 'archive failure';
      store = ActiveOrderStore(flaky);
      getIt.registerSingleton<CollectedShopsStore>(CollectedShopsStore(prefs));
      getIt.registerSingleton<ConfirmShopCollectedUseCase>(
        ConfirmShopCollectedUseCase(repository),
      );
      getIt.registerSingleton<MarkOrderOnTheWayUseCase>(
        MarkOrderOnTheWayUseCase(repository),
      );
      final response = Completer<Result<CaptainWorkflowUpdate>>();
      when(
        () => repository.updateShipmentWorkflow(
          41,
          ShipmentAction.confirmReturns,
        ),
      ).thenAnswer((_) => response.future);
      final cubit = buildCubit();
      final router = GoRouter(
        initialLocation: '/driver/order_details/41',
        routes: [
          GoRoute(
            path: '/driver/home',
            builder: (context, state) =>
                const Scaffold(body: Text('Driver home')),
          ),
          GoRoute(
            path: '/driver/order_details/:id',
            builder: (context, state) =>
                ActiveOrderDetailsScreen(orderId: state.pathParameters['id']!),
          ),
          GoRoute(
            path: '/driver/order_details/:id/complete',
            builder: (context, state) =>
                OrderCompletionScreen(orderId: state.pathParameters['id']!),
          ),
        ],
      );
      try {
        await tester.pump();
        expect(cubit.state.activeOrder?.id, 41);
        await tester.pumpWidget(
          BlocProvider.value(
            value: cubit,
            child: MaterialApp.router(
              theme: ThemeData(splashFactory: NoSplash.splashFactory),
              routerConfig: router,
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(OrderCompletionScreen), findsNothing);
        final finish = find.widgetWithText(ElevatedButton, 'تم');
        await tester.scrollUntilVisible(finish, 300, maxScrolls: 150);
        await tester.pumpAndSettle();
        await tester.tap(finish);
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsNothing);
        expect(find.byType(OrderCompletionScreen), findsOneWidget);
        expect(
          router.routerDelegate.currentConfiguration.last.matchedLocation,
          '/driver/order_details/41/complete',
        );
        expect(find.text('إجمالي التحصيل'), findsOneWidget);
        expect(find.text('تحصيل الشحنات المسلّمة'), findsOneWidget);
        expect(find.text('سعر التوصيل'), findsOneWidget);
        expect(find.text('40.50 ج.م'), findsOneWidget);
        expect(find.text('20.50 ج.م'), findsOneWidget);
        expect(find.text('20.00 ج.م'), findsOneWidget);
        expect(
          find.text(
            'بالضغط على «إنهاء» تؤكد إرجاع كل الشحنات الملغاة إلى الراسل في عنوانه الأصلي:',
          ),
          findsOneWidget,
        );
        expect(find.text('Shared sender'), findsOneWidget);
        expect(find.text('Shared pickup'), findsOneWidget);
        expect(find.byType(CaptainShipmentsCard), findsNothing);
        expect(cubit.state.activeOrder, original);
        expect(store.readCompleted(), isEmpty);
        verifyNever(
          () => repository.updateShipmentWorkflow(
            41,
            ShipmentAction.confirmReturns,
          ),
        );
        final confirm = find.widgetWithText(ElevatedButton, 'إنهاء');
        await tester.ensureVisible(confirm);
        await tester.pumpAndSettle();
        await tester.tap(confirm);
        await tester.pump();
        expect(find.byType(AlertDialog), findsNothing);
        expect(
          tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
          isNull,
        );
        expect(cubit.state.activeOrder, original);
        expect(store.readCompleted(), isEmpty);
        expect(
          router.routerDelegate.currentConfiguration.last.matchedLocation,
          '/driver/order_details/41/complete',
        );
        remote = null;
        if (outcome == 'back during request') {
          router.pop();
          await tester.pump();
          await tester.pump(const Duration(seconds: 1));
          expect(find.byType(OrderCompletionScreen), findsNothing);
        }
        response.complete(
          outcome == 'request failure'
              ? const Failure('returns confirmation failed')
              : Success(
                  CaptainWorkflowUpdate.fromJson(
                    _v2(
                      phase: 'CLOSED',
                      status: 'COMPLETED',
                      pickups: pickups,
                      statuses: statuses,
                      fee: '20.00',
                    ),
                  ),
                ),
        );
        await tester.pumpAndSettle();
        if (outcome.endsWith('failure')) {
          expect(
            router.routerDelegate.currentConfiguration.last.matchedLocation,
            '/driver/order_details/41/complete',
          );
          expect(find.byType(OrderCompletionScreen), findsOneWidget);
          expect(find.text('40.50 ج.م'), findsOneWidget);
          expect(find.byType(SnackBar), findsOneWidget);
          expect(store.readCompleted(), isEmpty);
          expect(tester.widget<ElevatedButton>(confirm).onPressed, isNotNull);
          if (outcome == 'request failure') {
            expect(cubit.state.activeOrder, original);
            expect(store.read(), original);
          } else {
            expect(cubit.state.activeOrder!.isConfirmedTerminal, isTrue);
            expect(store.read()!.isConfirmedTerminal, isTrue);
            flaky.failHistory = false;
            await tester.ensureVisible(confirm);
            await tester.pumpAndSettle();
            await tester.tap(confirm);
            await tester.pumpAndSettle();
          }
        }
        if (outcome != 'request failure') {
          expect(cubit.state.activeOrder, isNull);
          expect(store.read(), isNull);
          expect(store.readCompleted().single.isConfirmedTerminal, isTrue);
          expect(store.readCompleted().single.deliveredShipmentCount, 1);
          expect(
            router.routerDelegate.currentConfiguration.last.matchedLocation,
            '/driver/home',
          );
          expect(find.text('Driver home'), findsOneWidget);
          expect(find.byType(OrderCompletionScreen), findsNothing);
          router.push('/driver/order_details/41/complete');
          await tester.pumpAndSettle();
          expect(find.text('40.50 ج.م'), findsOneWidget);
          expect(find.textContaining('بالضغط على «إنهاء»'), findsNothing);
          await tester.ensureVisible(confirm);
          await tester.pumpAndSettle();
          await tester.tap(confirm);
          await tester.pumpAndSettle();
          expect(
            router.routerDelegate.currentConfiguration.last.matchedLocation,
            '/driver/home',
          );
          expect(store.readCompleted(), hasLength(1));
        }
        verify(
          () => repository.updateShipmentWorkflow(
            41,
            ShipmentAction.confirmReturns,
          ),
        ).called(1);
        expect(tester.takeException(), isNull);
      } finally {
        await tester.pumpWidget(const SizedBox.shrink());
        router.dispose();
        await cubit.close();
      }
    });
  }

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
          final second = find.descendant(
            of: find.byKey(const ValueKey('captain-shipment-102')),
            matching: find.widgetWithText(ElevatedButton, 'تم'),
          );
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
          expect(second, findsNothing);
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
            theme: AppTheme.lightTheme.copyWith(
              splashFactory: NoSplash.splashFactory,
            ),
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
        final last = find.descendant(
          of: find.byKey(const ValueKey('captain-shipment-106')),
          matching: find.widgetWithText(ElevatedButton, 'تم'),
        );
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
