import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/network/connectivity_cubit.dart';
import '../../../../core/network/result.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/models/shipment_workflow.dart';
import '../../data/active_order_store.dart';
import '../../domain/entities/captain_order_entity.dart';
import '../../domain/usecases/accept_order_usecase.dart';
import '../../domain/usecases/deliver_order_usecase.dart';
import '../../domain/usecases/get_available_order_usecase.dart';
import '../../domain/usecases/get_captain_status_usecase.dart';
import '../../domain/usecases/reject_order_usecase.dart';
import '../../domain/usecases/update_status_usecase.dart';
import 'driver_session_state.dart';

@lazySingleton
class DriverSessionCubit extends Cubit<DriverSessionState> {
  final GetAvailableOrderUseCase _getAvailableOrder;
  final AcceptOrderUseCase _acceptOrder;
  final RejectOrderUseCase _rejectOrder;
  final DeliverOrderUseCase _deliverOrder;
  final UpdateStatusUseCase _updateStatus;
  final GetCaptainStatusUseCase _getStatus;
  final ActiveOrderStore _activeOrderStore;
  final ConnectivityCubit _connectivity;
  final StorageService _storage;
  StreamSubscription<ConnectivityState>? _connectivitySub;

  // The epoch also invalidates work across reset/init within the same login.
  int _sessionEpoch = 0;
  int? _sessionGeneration;
  int _availabilityRevision = 0;
  bool _isUpdatingStatus = false;
  Object? _deliveryRequest;
  int _activeOrderEpoch = 0;
  (int, int) get deliveryIdentity => (_sessionEpoch, _activeOrderEpoch);

  /// Foreground reconciliation of availability and the current assignment.
  static const pollInterval = Duration(seconds: 30);
  Timer? _pollTimer;

  DriverSessionCubit(
    this._getAvailableOrder,
    this._acceptOrder,
    this._rejectOrder,
    this._deliverOrder,
    this._updateStatus,
    this._getStatus,
    this._activeOrderStore,
    this._connectivity,
    this._storage,
  ) : super(const DriverSessionInitial()) {
    _connectivitySub = _connectivity.stream.listen(_onConnectivityChanged);
    init();
  }

  void _onConnectivityChanged(ConnectivityState connectivityState) {
    if (!_isCurrentSession(_sessionEpoch)) return;
    if (connectivityState is ConnectivityOffline) {
      _availabilityRevision++;
      _pollTimer?.cancel();
      emit(_ready().copyWith(availabilitySync: AvailabilitySync.offline));
    } else {
      _startPolling();
      unawaited(refreshNow());
    }
  }

  /// Idempotent entry point for the driver shell — re-initialises only after a
  /// [reset], so navigating between driver tabs doesn't restart polling.
  void ensureStarted() {
    if (state is DriverSessionInitial) init();
  }

  bool _isCurrentSession(int epoch) {
    final generation = _sessionGeneration;
    return !isClosed &&
        epoch == _sessionEpoch &&
        generation != null &&
        _storage.isCurrentSession(generation) &&
        _storage.getUserRole() == 'driver';
  }

  /// Cached orders survive restart; availability must be confirmed by the server.
  void init() {
    if (isClosed ||
        state is! DriverSessionInitial ||
        _storage.isLoggingOut ||
        _storage.getUserRole() != 'driver') {
      return;
    }
    _sessionEpoch++;
    _sessionGeneration = _storage.sessionGeneration;
    final cachedActive = _activeOrderStore.read();
    emit(
      DriverSessionReady(
        activeOrder:
            cachedActive?.isInProgress == true ||
                cachedActive?.isConfirmedTerminal == true
            ? cachedActive
            : null,
        availableOffer: cachedActive?.isPending == true ? cachedActive : null,
        completedOrders: _activeOrderStore.readCompleted(),
        isAvailable: false,
        availabilitySync: AvailabilitySync.checking,
      ),
    );
    unawaited(refreshNow());
    _startPolling();
  }

  void _startPolling() {
    if (!_isCurrentSession(_sessionEpoch) || _connectivity.isOffline) return;
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(pollInterval, (_) => _pollTick());
  }

  /// Avoid overlapping timer reads while an explicit refresh is pending.
  Future<void> _pollTick() async {
    if (state.availabilitySync == AvailabilitySync.checking ||
        state.availabilitySync == AvailabilitySync.checkingAssignment ||
        _isUpdatingStatus) {
      return;
    }
    await refreshNow();
  }

  /// Used on startup, resume, reconnect, polling and pull-to-refresh.
  Future<void> refreshNow() async {
    final epoch = _sessionEpoch;
    if (!_isCurrentSession(epoch) ||
        _isUpdatingStatus ||
        (state is DriverSessionReady &&
            (state as DriverSessionReady).isAccepting)) {
      return;
    }
    final terminal = state.activeOrder;
    if (terminal?.isConfirmedTerminal == true) {
      _isUpdatingStatus = true;
      try {
        await _finishDeliveredOrder(epoch, _activeOrderEpoch, terminal!.id);
      } catch (_) {
        if (_isCurrentSession(epoch)) {
          emit(
            _ready().copyWith(
              availabilitySync: AvailabilitySync.failed,
              snackbarMessage:
                  'تم إنهاء الطلب على الخادم، تعذر حفظ السجل محلياً. أعد التحديث.',
            ),
          );
        }
        return;
      } finally {
        if (_isCurrentSession(epoch)) _isUpdatingStatus = false;
      }
      if (!_isCurrentSession(epoch)) return;
    }
    final sync = _syncAvailability();
    final revision = _availabilityRevision;
    await sync;
    if (!_isCurrentSession(epoch) ||
        _connectivity.isOffline ||
        revision != _availabilityRevision) {
      return;
    }
    if (state.activeOrder != null) {
      await _checkStillAssigned();
    } else {
      await refreshAvailableOrder();
    }
  }

  Future<void> _syncAvailability() async {
    final epoch = _sessionEpoch;
    if (!_isCurrentSession(epoch) || _isUpdatingStatus) return;
    final revision = ++_availabilityRevision;
    if (_connectivity.isOffline) {
      emit(_ready().copyWith(availabilitySync: AvailabilitySync.offline));
      return;
    }
    emit(_ready().copyWith(availabilitySync: AvailabilitySync.checking));
    final result = await _getStatus();
    if (!_isCurrentSession(epoch) || revision != _availabilityRevision) return;
    switch (result) {
      case Success(data: final available):
        final isAvailable = available && state.activeOrder == null;
        await _activeOrderStore.saveIsAvailable(isAvailable);
        if (!_isCurrentSession(epoch) || revision != _availabilityRevision) {
          return;
        }
        emit(
          _ready().copyWith(
            isAvailable: isAvailable,
            availabilitySync: AvailabilitySync.checkingAssignment,
          ),
        );
      case Failure():
        // A failed read says nothing about the captain's server-side choice.
        emit(_ready().copyWith(availabilitySync: AvailabilitySync.failed));
    }
  }

  Future<void> _checkStillAssigned() async {
    final epoch = _sessionEpoch;
    if (!_isCurrentSession(epoch)) return;
    final activeOrder = state.activeOrder;
    if (activeOrder == null) return;
    final revision = _availabilityRevision;

    final result = await _getAvailableOrder();
    if (!_isCurrentSession(epoch) ||
        revision != _availabilityRevision ||
        state.activeOrder?.id != activeOrder.id) {
      return;
    }

    switch (result) {
      case Success(data: final order):
        // Same id AND still IN_PROGRESS means genuinely ours. Same id but
        // back to PENDING means an admin pulled it and it looped straight
        // back to this captain (single-captain pool) — fall through and
        // release so it goes through a fresh Accept instead of staying
        // silently "active" on an order that's actually up for grabs again.
        if (order != null && order.id == activeOrder.id && order.isInProgress) {
          await _activeOrderStore.save(
            order,
            isCurrentSession: () =>
                _isCurrentSession(epoch) && revision == _availabilityRevision,
          );
          if (!_isCurrentSession(epoch) ||
              revision != _availabilityRevision ||
              state.activeOrder?.id != order.id) {
            return;
          }
          emit(
            _ready().copyWith(
              activeOrder: order,
              availabilitySync:
                  state.availabilitySync == AvailabilitySync.checkingAssignment
                  ? AvailabilitySync.confirmed
                  : state.availabilitySync,
            ),
          );
          return;
        }
      case Failure():
        // Failed reads cannot establish that a cached assignment was removed.
        emit(_ready().copyWith(availabilitySync: AvailabilitySync.failed));
        return;
    }

    // A final child may already be committed while its PATCH reply is still
    // pending. Keep the snapshot until that reply can archive it; the next
    // reconciliation reads the new assignment instead of invalidating delivery.
    // Failed reads also keep the snapshot: only a positive GET (Success with
    // null/different/non-IN_PROGRESS) proves the assignment is gone.
    if (_deliveryRequest != null && activeOrder.hasShipments) {
      emit(_ready().copyWith(availabilitySync: AvailabilitySync.failed));
      return;
    }
    // V1 internal (workflow v2) mirrors shopping here: a positive assignment
    // loss after admin handover clears the stale card via poll/resume/pull,
    // without logout/login. Failure and in-flight delivery above still keep
    // custody so a lost terminal reply can be retried.
    await _releaseStaleOrder(epoch);
  }

  /// A failed mutation is ambiguous; only a fresh read can release the order.
  Future<void> reconcileActiveOrder(int orderId) async {
    if (!_isCurrentSession(_sessionEpoch) || state.activeOrder?.id != orderId) {
      return;
    }
    // Restart both reads so invalidating a poll cannot strand its checking state.
    await refreshNow();
  }

  /// Reconcile availability after releasing a stale local assignment.
  Future<void> _releaseStaleOrder(int epoch) async {
    if (!_isCurrentSession(epoch)) return;
    _activeOrderEpoch++;
    final revision = ++_availabilityRevision;
    await _activeOrderStore.clearActive();
    if (!_isCurrentSession(epoch) || revision != _availabilityRevision) return;
    emit(
      _ready().copyWith(
        clearActiveOrder: true,
        isAvailable: false,
        availabilitySync: AvailabilitySync.checking,
        clearAvailableOffer: true,
        snackbarMessage: 'تغيرت حالة طلبك الحالي، جارٍ التحقق من حالة التوفر',
      ),
    );
    await refreshNow();
  }

  /// Stops polling and drops all in-memory session data. Needed because this
  /// cubit is a singleton — without it, the next captain to sign in on the same
  /// device would inherit the previous one's orders.
  void reset() {
    _sessionEpoch++;
    _sessionGeneration = null;
    _availabilityRevision++;
    _isUpdatingStatus = false;
    _deliveryRequest = null;
    _activeOrderEpoch++;
    _pollTimer?.cancel();
    _pollTimer = null;
    if (!isClosed) emit(const DriverSessionInitial());
  }

  /// A reserved assignment sets availability false, so read orders even then.
  Future<void> refreshAvailableOrder() async {
    final epoch = _sessionEpoch;
    if (!_isCurrentSession(epoch)) return;
    if (state.activeOrder != null ||
        _ready().isAccepting ||
        _connectivity.isOffline ||
        _isUpdatingStatus ||
        state.availabilitySync == AvailabilitySync.checking) {
      return;
    }
    final revision = _availabilityRevision;

    final result = await _getAvailableOrder();
    if (!_isCurrentSession(epoch) ||
        revision != _availabilityRevision ||
        state.activeOrder != null) {
      return;
    }

    switch (result) {
      case Success(data: final order):
        if (order != null && order.isInProgress) {
          // GET /captain/order doubles as "your resumed order" whenever the
          // local cache of it was lost (app reinstalled, storage cleared,
          // new device) — the backend still has it assigned IN_PROGRESS to
          // this captain. Treating it as a fresh offer would let the captain
          // "accept" an order already theirs, which the backend then rejects
          // as assigned to another captain (itself, pre-reinstall). Resume it
          // directly instead, and re-cache it so this doesn't repeat.
          await _resumeAsActiveOrder(order, epoch);
          return;
        }
        final offer = order?.isPending == true ? order : null;
        emit(
          _ready().copyWith(
            availableOffer: offer,
            clearAvailableOffer: offer == null,
            availabilitySync:
                state.availabilitySync == AvailabilitySync.checkingAssignment
                ? AvailabilitySync.confirmed
                : state.availabilitySync,
          ),
        );
      case Failure():
        // Do not enable availability until a busy assignment can be ruled out.
        emit(_ready().copyWith(availabilitySync: AvailabilitySync.failed));
    }
  }

  Future<void> _resumeAsActiveOrder(CaptainOrderEntity order, int epoch) async {
    if (!_isCurrentSession(epoch) || !order.isInProgress) return;
    _activeOrderEpoch++;
    final revision = ++_availabilityRevision;
    await _activeOrderStore.save(
      order,
      isCurrentSession: () =>
          _isCurrentSession(epoch) && revision == _availabilityRevision,
    );
    if (!_isCurrentSession(epoch) || revision != _availabilityRevision) return;
    await _activeOrderStore.saveIsAvailable(false);
    if (!_isCurrentSession(epoch) || revision != _availabilityRevision) return;
    emit(
      _ready().copyWith(
        activeOrder: order,
        clearAvailableOffer: true,
        isAvailable: false,
        availabilitySync: _connectivity.isOffline
            ? AvailabilitySync.offline
            : AvailabilitySync.confirmed,
      ),
    );
  }

  Future<void> acceptCurrentOffer() async {
    final epoch = _sessionEpoch;
    if (!_isCurrentSession(epoch)) return;
    final offer = state.availableOffer;
    if (offer == null ||
        !offer.supportsOffer ||
        state.activeOrder != null ||
        _isUpdatingStatus ||
        _connectivity.isOffline ||
        state.availabilitySync != AvailabilitySync.confirmed ||
        (state is DriverSessionReady &&
            (state as DriverSessionReady).isAccepting)) {
      return;
    }
    _availabilityRevision++;

    emit(_ready().copyWith(isAccepting: true));
    final result = await _acceptOrder();
    if (!_isCurrentSession(epoch)) return;

    // Accept has no order-id body. Neither HTTP success nor a repeated PENDING
    // offer proves which assignment was accepted. Always read after the POST.
    final recheck = await _getAvailableOrder();
    if (!_isCurrentSession(epoch)) return;
    if (recheck case Success(data: final assigned)
        when assigned != null &&
            assigned.id == offer.id &&
            assigned.isInProgress) {
      await _resumeAsActiveOrder(assigned, epoch);
      if (!_isCurrentSession(epoch)) return;
      emit(_ready().copyWith(isAccepting: false));
      return;
    }

    final message = result is Failure<String>
        ? result.message
        : 'تعذر تأكيد قبول الطلب، حاول مرة أخرى';
    switch (recheck) {
      case Failure():
        // Keep the offer retryable; a timeout may follow a committed accept.
        emit(_ready().copyWith(isAccepting: false, snackbarMessage: message));
      case Success(data: final assigned):
        emit(
          _ready().copyWith(
            availableOffer: assigned?.isPending == true ? assigned : null,
            clearAvailableOffer: assigned?.isPending != true,
            isAccepting: false,
            snackbarMessage: message,
          ),
        );
        // A different active assignment is recovered by the normal read path,
        // never by stamping the original offer as accepted.
        if (assigned != null && assigned.isInProgress) await refreshNow();
    }
  }

  /// Rejects the current offer on the backend, freeing it back into the
  /// unassigned pool (this captain will not get it offered again), then
  /// immediately polls instead of waiting out the interval. Getting a *new*
  /// offer still depends on the admin worker/1 reassignment sweep having run.
  ///
  /// A failed reject call is not restored as an error banner — the backend
  /// reuses a client-facing "no captains available" message on this endpoint
  /// too (see refreshAvailableOrder), so a stale local offer plus that raw
  /// message is worse than just re-polling for whatever is actually true now.
  Future<void> declineCurrentOffer() async {
    final epoch = _sessionEpoch;
    if (!_isCurrentSession(epoch)) return;
    final offer = state.availableOffer;
    if (offer == null ||
        !offer.supportsOffer ||
        _isUpdatingStatus ||
        _connectivity.isOffline ||
        (state is DriverSessionReady &&
            (state as DriverSessionReady).isAccepting)) {
      return;
    }
    _availabilityRevision++;
    _isUpdatingStatus = true;
    emit(
      _ready().copyWith(
        clearAvailableOffer: true,
        availabilitySync: AvailabilitySync.updating,
      ),
    );
    await _rejectOrder();
    if (!_isCurrentSession(epoch)) return;
    _isUpdatingStatus = false;
    await refreshNow();
  }

  /// Closes the order out on the backend.
  Future<void> completeActiveOrder() async {
    final epoch = _sessionEpoch;
    final order = state.activeOrder;
    if (!_isCurrentSession(epoch) ||
        order == null ||
        order.hasShipments ||
        !order.workflow.isLegacy ||
        _deliveryRequest != null) {
      return;
    }
    final assignment = _activeOrderEpoch;
    final request = Object();
    _deliveryRequest = request;
    emit(_ready().copyWith(isDelivering: true));
    var committing = false;
    try {
      final result = await _deliverOrder();
      if (!_isCurrentOrder(epoch, assignment, order.id)) return;
      if (result case Failure(message: final message)) {
        emit(_ready().copyWith(snackbarMessage: message));
        return;
      }
      committing = true;
      await _finishDeliveredOrder(epoch, assignment, order.id);
    } finally {
      if (identical(_deliveryRequest, request)) {
        _deliveryRequest = null;
        if (committing) _isUpdatingStatus = false;
        if (_isCurrentSession(epoch)) {
          emit(_ready().copyWith(isDelivering: false));
        }
      }
    }
    if (_isCurrentSession(epoch) && state.activeOrder == null) {
      await refreshNow();
    }
  }

  bool _isCurrentOrder(int epoch, int assignment, int orderId) =>
      _isCurrentSession(epoch) &&
      assignment == _activeOrderEpoch &&
      state.activeOrder?.id == orderId;

  Future<void> completeShipment(int orderId, int shipmentId) async {
    if (state.activeOrder?.workflow.isLegacy == false) {
      await updateShipmentWorkflow(
        orderId,
        ShipmentAction.deliver,
        shipmentId: shipmentId,
      );
      return;
    }
    final epoch = _sessionEpoch;
    final order = state.activeOrder;
    if (!_isCurrentSession(epoch) ||
        order?.id != orderId ||
        order == null ||
        !order.isInProgress ||
        !order.hasShipments ||
        _deliveryRequest != null ||
        !order.shipments.any(
          (s) => s.id == shipmentId && order.canDeliverShipment(s),
        )) {
      return;
    }
    final assignment = _activeOrderEpoch;
    final request = Object();
    _deliveryRequest = request;
    emit(
      _ready().copyWith(isDelivering: true, deliveringShipmentId: shipmentId),
    );
    var committing = false;
    try {
      final result = await _deliverOrder.deliverShipment(orderId, shipmentId);
      if (!_isCurrentOrder(epoch, assignment, orderId)) return;
      switch (result) {
        case Failure(message: final message):
          emit(_ready().copyWith(snackbarMessage: message));
          return;
        case Success(data: final delivery):
          if (delivery.orderId != orderId ||
              delivery.shipmentId != shipmentId ||
              !['IN_PROGRESS', 'COMPLETED'].contains(delivery.status)) {
            emit(
              _ready().copyWith(
                snackbarMessage: 'تعذر تأكيد التسليم، حاول مرة أخرى',
              ),
            );
            return;
          }
          // Merge into the latest same-assignment snapshot, not the one captured
          // before the request: polling may already have updated other children.
          _availabilityRevision++;
          committing = true;
          _isUpdatingStatus = true;
          final current = state.activeOrder!;
          final updated =
              delivery.workflowUpdate?.merge(current) ??
              current.copyWith(
                status: delivery.status,
                shipments: current.numberedShipments
                    .map(
                      (child) =>
                          child.id == shipmentId ||
                              delivery.status == 'COMPLETED'
                          ? child.completed()
                          : child,
                    )
                    .toList(),
              );
          await _activeOrderStore.save(
            updated,
            isCurrentSession: () => _isCurrentOrder(epoch, assignment, orderId),
          );
          if (!_isCurrentOrder(epoch, assignment, orderId)) return;
          emit(
            _ready().copyWith(
              activeOrder: updated,
              availabilitySync: _connectivity.isOffline
                  ? AvailabilitySync.offline
                  : AvailabilitySync.confirmed,
            ),
          );
          if (delivery.status == 'COMPLETED') {
            await _finishDeliveredOrder(epoch, assignment, orderId);
          }
      }
    } finally {
      if (identical(_deliveryRequest, request)) {
        _deliveryRequest = null;
        if (committing) _isUpdatingStatus = false;
        if (_isCurrentSession(epoch)) {
          emit(_ready().copyWith(isDelivering: false));
        }
      }
    }
    if (_isCurrentSession(epoch) && state.activeOrder == null) {
      await refreshNow();
    }
  }

  Future<void> updateShipmentWorkflow(
    int orderId,
    ShipmentAction action, {
    int? shipmentId,
    String? pickupStatus,
    String? reason,
    String? note,
  }) async {
    final epoch = _sessionEpoch;
    final order = state.activeOrder;
    if (!_isCurrentSession(epoch) ||
        order == null ||
        order.id != orderId ||
        !order.isInProgress ||
        !order.workflow.isV2 ||
        !order.workflow.isKnown ||
        _deliveryRequest != null ||
        _isUpdatingStatus ||
        _connectivity.isOffline) {
      return;
    }
    final child = order.shipments.where((s) => s.id == shipmentId).firstOrNull;
    final allowed = switch (action) {
      ShipmentAction.pickup =>
        order.workflow.phase == 'PICKUP' &&
            child != null &&
            [
              'UNDECIDED',
              'PICKED_UP',
              'REJECTED',
            ].contains(child.outcome.pickupStatus) &&
            ['PICKED_UP', 'REJECTED'].contains(pickupStatus),
      ShipmentAction.finalizePickup =>
        order.canFinalizePickup && shipmentId == null,
      ShipmentAction.deliver =>
        child != null && order.canDeliverShipment(child),
      ShipmentAction.cancel =>
        child != null &&
            order.canDeliverShipment(child) &&
            shipmentCancelReasons.containsKey(reason) &&
            (note?.trim().length ?? 0) <= 300 &&
            (reason != 'OTHER' || (note?.trim().isNotEmpty ?? false)),
      ShipmentAction.confirmReturns =>
        shipmentId == null && order.workflow.phase == 'RETURNS',
    };
    if (!allowed) return;
    final assignment = _activeOrderEpoch;
    final request = Object();
    _deliveryRequest = request;
    // No overlapping GET may replace an authoritative mutation snapshot.
    final pickupRevision = order.workflow.pickupRevision;
    _availabilityRevision++;
    _isUpdatingStatus = true;
    emit(
      _ready().copyWith(isDelivering: true, deliveringShipmentId: shipmentId),
    );
    var reconcile = false;
    try {
      final result = await _deliverOrder.updateShipmentWorkflow(
        orderId,
        action,
        shipmentId: shipmentId,
        pickupStatus: pickupStatus,
        expectedPickupRevision:
            action == ShipmentAction.pickup ||
                action == ShipmentAction.finalizePickup
            ? pickupRevision
            : null,
        reason: reason,
        note: note?.trim(),
      );
      if (!_isCurrentOrder(epoch, assignment, orderId)) return;
      switch (result) {
        case Failure(message: final message):
          reconcile = true;
          emit(_ready().copyWith(snackbarMessage: message));
        case Success(data: final update):
          if (update.shipmentId != shipmentId) {
            throw const FormatException('Mismatched action');
          }
          final updated = update.merge(state.activeOrder!);
          _availabilityRevision++;
          emit(
            _ready().copyWith(
              activeOrder: updated,
              availabilitySync: _connectivity.isOffline
                  ? AvailabilitySync.offline
                  : AvailabilitySync.confirmed,
            ),
          );
          if (updated.workflow.phase == 'CLOSED') {
            await _finishDeliveredOrder(epoch, assignment, orderId);
            reconcile = true;
          } else {
            await _activeOrderStore.save(
              updated,
              isCurrentSession: () =>
                  _isCurrentOrder(epoch, assignment, orderId),
            );
          }
      }
    } catch (_) {
      if (_isCurrentOrder(epoch, assignment, orderId)) {
        reconcile = true;
        emit(
          _ready().copyWith(
            snackbarMessage: 'تعذر تأكيد الإجراء، جارٍ تحديث حالة الطلب',
          ),
        );
      }
    } finally {
      if (identical(_deliveryRequest, request)) {
        _deliveryRequest = null;
        _isUpdatingStatus = false;
        if (_isCurrentSession(epoch)) {
          emit(_ready().copyWith(isDelivering: false));
        }
      }
    }
    if (reconcile && _isCurrentSession(epoch)) await refreshNow();
  }

  Future<void> _finishDeliveredOrder(
    int epoch,
    int assignment,
    int orderId,
  ) async {
    _availabilityRevision++;
    _isUpdatingStatus = true;
    final order = state.activeOrder;
    if (!_isCurrentOrder(epoch, assignment, orderId) || order == null) return;
    if (order.isConfirmedTerminal) {
      await _activeOrderStore.save(
        order,
        isCurrentSession: () => _isCurrentOrder(epoch, assignment, orderId),
      );
    }
    await _activeOrderStore.complete(
      order: order,
      isCurrentSession: () => _isCurrentOrder(epoch, assignment, orderId),
    );
    if (!_isCurrentOrder(epoch, assignment, orderId)) return;
    _activeOrderEpoch++;
    _availabilityRevision++;
    emit(
      _ready().copyWith(
        clearActiveOrder: true,
        completedOrders: _activeOrderStore.readCompleted(),
        isAvailable: false,
        availabilitySync: AvailabilitySync.checking,
      ),
    );
  }

  Future<void> toggleAvailability() async {
    final epoch = _sessionEpoch;
    if (!_isCurrentSession(epoch)) return;
    if (state.activeOrder != null ||
        _isUpdatingStatus ||
        _connectivity.isOffline ||
        state.availabilitySync != AvailabilitySync.confirmed ||
        (state is DriverSessionReady &&
            (state as DriverSessionReady).isAccepting)) {
      return;
    }
    final nowAvailable = !state.isAvailable;
    _isUpdatingStatus = true;
    _availabilityRevision++;
    emit(_ready().copyWith(availabilitySync: AvailabilitySync.updating));
    final result = await _updateStatus(nowAvailable);
    if (!_isCurrentSession(epoch)) return;
    _isUpdatingStatus = false;
    // A timeout may follow a committed write; even HTTP 200 can be a no-op.
    await refreshNow();
    if (!_isCurrentSession(epoch)) return;
    if (result case Failure(message: final message)) {
      emit(_ready().copyWith(snackbarMessage: message));
    }
  }

  CaptainOrderEntity? getOrderById(String id) {
    final orderId = int.tryParse(id);
    if (orderId == null) return null;
    if (state.activeOrder?.id == orderId) return state.activeOrder;
    if (state.availableOffer?.id == orderId) return state.availableOffer;
    for (final order in state.completedOrders) {
      if (order.id == orderId) return order;
    }
    return null;
  }

  /// Current state rebased as `DriverSessionReady` so `copyWith` is always available,
  /// including right after an error or while still loading.
  DriverSessionReady _ready() {
    final current = state;
    if (current is DriverSessionReady) return current;
    return DriverSessionReady(
      availableOffer: current.availableOffer,
      activeOrder: current.activeOrder,
      completedOrders: current.completedOrders,
      isAvailable: current.isAvailable,
      availabilitySync: current.availabilitySync,
    );
  }

  @override
  Future<void> close() {
    _pollTimer?.cancel();
    _connectivitySub?.cancel();
    return super.close();
  }
}
