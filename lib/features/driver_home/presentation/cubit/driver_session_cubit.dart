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

  Future<Result<List<CaptainOrderEntity>>> _readRemoteOrders() async {
    try {
      final dynamic allFuture = _getAvailableOrder.getAll();
      if (allFuture is Future<Result<List<CaptainOrderEntity>>>) {
        return await allFuture;
      }
    } catch (_) {}
    final single = await _getAvailableOrder();
    return switch (single) {
      Success(data: final order) => Success(order != null ? [order] : const []),
      Failure(message: final message) => Failure(message),
    };
  }

  Future<Result<String>> _callAccept(int? orderId) async {
    if (orderId != null) {
      try {
        final dynamic future = _acceptOrder(orderId: orderId);
        if (future is Future<Result<String>>) return await future;
      } catch (_) {}
    }
    return _acceptOrder();
  }

  Future<Result<void>> _callReject(int? orderId) async {
    if (orderId != null) {
      try {
        final dynamic future = _rejectOrder(orderId: orderId);
        if (future is Future<Result<void>>) return await future;
      } catch (_) {}
    }
    return _rejectOrder();
  }

  Future<Result<void>> _callDeliver(int? orderId) async {
    if (orderId != null) {
      try {
        final dynamic future = _deliverOrder(orderId: orderId);
        if (future is Future<Result<void>>) return await future;
      } catch (_) {}
    }
    return _deliverOrder();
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
    final cachedAll = _activeOrderStore.readAll();
    final cachedActives = cachedAll
        .where((o) => o.isInProgress || o.isConfirmedTerminal)
        .toList();
    final cachedOffers = cachedAll.where((o) => o.isPending).toList();
    emit(
      DriverSessionReady(
        activeOrder: cachedActives.firstOrNull,
        activeOrders: cachedActives,
        availableOffer: cachedOffers.firstOrNull,
        availableOffers: cachedOffers,
        completedOrders: _activeOrderStore.readCompleted(),
        isAvailable: false,
        availabilitySync: AvailabilitySync.checking,
      ),
    );
    unawaited(refreshNow());
    _startPolling();
  }

  bool _isBackgrounded = false;

  /// Pauses periodic polling while the app is backgrounded to save battery
  /// and network traffic, and resumes cleanly when foregrounded again.
  void setAppForegrounded(bool foregrounded) {
    final backgrounded = !foregrounded;
    if (_isBackgrounded == backgrounded) return;
    _isBackgrounded = backgrounded;
    if (backgrounded) {
      _pollTimer?.cancel();
      _pollTimer = null;
    } else if (state is DriverSessionReady) {
      _startPolling();
    }
  }

  void _startPolling() {
    if (_isBackgrounded || !_isCurrentSession(_sessionEpoch) || _connectivity.isOffline) return;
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
    final terminals = state.activeOrders
        .where((o) => o.isConfirmedTerminal)
        .toList();
    if (terminals.isNotEmpty) {
      _isUpdatingStatus = true;
      try {
        for (final terminal in terminals) {
          await _finishDeliveredOrder(epoch, _activeOrderEpoch, terminal.id);
          if (!_isCurrentSession(epoch)) return;
        }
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
    if (state.activeOrders.isNotEmpty) {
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
        final isAvailable = available && state.activeOrders.isEmpty;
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
    final activeOrders = state.activeOrders;
    if (activeOrders.isEmpty) return;
    final revision = _availabilityRevision;

    final result = await _readRemoteOrders();
    if (!_isCurrentSession(epoch) ||
        revision != _availabilityRevision ||
        state.activeOrders.isEmpty) {
      return;
    }

    switch (result) {
      case Success(data: final remoteOrders):
        final remoteInProgress = remoteOrders
            .where((o) => o.isInProgress)
            .toList();
        final remoteOffers = remoteOrders.where((o) => o.isPending).toList();
        if (remoteInProgress.isNotEmpty) {
          await _activeOrderStore.saveAll(
            remoteInProgress,
            isCurrentSession: () =>
                _isCurrentSession(epoch) && revision == _availabilityRevision,
          );
          if (!_isCurrentSession(epoch) || revision != _availabilityRevision) {
            return;
          }
          emit(
            _ready().copyWith(
              activeOrder: remoteInProgress.first,
              activeOrders: remoteInProgress,
              availableOffer: remoteOffers.firstOrNull,
              availableOffers: remoteOffers,
              clearAvailableOffer: remoteOffers.isEmpty,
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
    if (_deliveryRequest != null &&
        activeOrders.any((o) => o.hasShipments)) {
      emit(_ready().copyWith(availabilitySync: AvailabilitySync.failed));
      return;
    }
    await _releaseStaleOrder(epoch);
  }

  /// A failed mutation is ambiguous; only a fresh read can release the order.
  Future<void> reconcileActiveOrder(int orderId) async {
    if (!_isCurrentSession(_sessionEpoch) || !state.isOrderActive(orderId)) {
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
    if (state.activeOrders.isNotEmpty ||
        _ready().isAccepting ||
        _connectivity.isOffline ||
        _isUpdatingStatus ||
        state.availabilitySync == AvailabilitySync.checking) {
      return;
    }
    final revision = _availabilityRevision;

    final result = await _readRemoteOrders();
    if (!_isCurrentSession(epoch) ||
        revision != _availabilityRevision ||
        state.activeOrders.isNotEmpty) {
      return;
    }

    switch (result) {
      case Success(data: final remoteOrders):
        final inProgress = remoteOrders.where((o) => o.isInProgress).toList();
        final offers = remoteOrders.where((o) => o.isPending).toList();
        if (inProgress.isNotEmpty) {
          await _resumeAsActiveOrders(
            inProgress,
            epoch,
            availableOffers: offers,
          );
          return;
        }
        emit(
          _ready().copyWith(
            availableOffer: offers.firstOrNull,
            availableOffers: offers,
            clearAvailableOffer: offers.isEmpty,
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

  Future<void> _resumeAsActiveOrders(
    List<CaptainOrderEntity> orders,
    int epoch, {
    List<CaptainOrderEntity> availableOffers = const [],
  }) async {
    final inProgress = orders.where((o) => o.isInProgress).toList();
    if (!_isCurrentSession(epoch) || inProgress.isEmpty) return;
    _activeOrderEpoch++;
    final revision = ++_availabilityRevision;
    await _activeOrderStore.saveAll(
      inProgress,
      isCurrentSession: () =>
          _isCurrentSession(epoch) && revision == _availabilityRevision,
    );
    if (!_isCurrentSession(epoch) || revision != _availabilityRevision) return;
    await _activeOrderStore.saveIsAvailable(false);
    if (!_isCurrentSession(epoch) || revision != _availabilityRevision) return;
    emit(
      _ready().copyWith(
        activeOrder: inProgress.first,
        activeOrders: inProgress,
        availableOffer: availableOffers.firstOrNull,
        availableOffers: availableOffers,
        clearAvailableOffer: availableOffers.isEmpty,
        isAvailable: false,
        availabilitySync: _connectivity.isOffline
            ? AvailabilitySync.offline
            : AvailabilitySync.confirmed,
      ),
    );
  }

  Future<void> acceptCurrentOffer({int? orderId}) async {
    final epoch = _sessionEpoch;
    if (!_isCurrentSession(epoch)) return;
    final offer = orderId != null
        ? state.availableOffers.where((o) => o.id == orderId).firstOrNull ??
              (state.availableOffer?.id == orderId
                  ? state.availableOffer
                  : null)
        : state.availableOffer;
    if (offer == null ||
        !offer.supportsOffer ||
        _isUpdatingStatus ||
        _connectivity.isOffline ||
        state.availabilitySync != AvailabilitySync.confirmed ||
        (state is DriverSessionReady &&
            (state as DriverSessionReady).isAccepting)) {
      return;
    }
    _availabilityRevision++;

    emit(_ready().copyWith(isAccepting: true));
    final result = await _callAccept(offer.id);
    if (!_isCurrentSession(epoch)) return;

    final recheck = await _readRemoteOrders();
    if (!_isCurrentSession(epoch)) return;
    if (recheck case Success(data: final remoteOrders)) {
      final inProgress = remoteOrders.where((o) => o.isInProgress).toList();
      final offers = remoteOrders.where((o) => o.isPending).toList();
      if (inProgress.any((o) => o.id == offer.id)) {
        await _resumeAsActiveOrders(inProgress, epoch, availableOffers: offers);
        if (!_isCurrentSession(epoch)) return;
        emit(_ready().copyWith(isAccepting: false));
        return;
      }
    }

    final message = result is Failure<String>
        ? result.message
        : 'تعذر تأكيد قبول الطلب، حاول مرة أخرى';
    switch (recheck) {
      case Failure():
        // Keep the offer retryable; a timeout may follow a committed accept.
        emit(_ready().copyWith(isAccepting: false, snackbarMessage: message));
      case Success(data: final remoteOrders):
        final offers = remoteOrders.where((o) => o.isPending).toList();
        final inProgress = remoteOrders.where((o) => o.isInProgress).toList();
        emit(
          _ready().copyWith(
            availableOffer: offers.firstOrNull,
            availableOffers: offers,
            clearAvailableOffer: offers.isEmpty,
            isAccepting: false,
            snackbarMessage: message,
          ),
        );
        if (inProgress.isNotEmpty) await refreshNow();
    }
  }

  Future<void> declineCurrentOffer({int? orderId}) async {
    final epoch = _sessionEpoch;
    if (!_isCurrentSession(epoch)) return;
    final offer = orderId != null
        ? state.availableOffers.where((o) => o.id == orderId).firstOrNull ??
              (state.availableOffer?.id == orderId
                  ? state.availableOffer
                  : null)
        : state.availableOffer;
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
    final remainingOffers = state.availableOffers
        .where((o) => o.id != offer.id)
        .toList();
    emit(
      _ready().copyWith(
        availableOffer: remainingOffers.firstOrNull,
        availableOffers: remainingOffers,
        clearAvailableOffer: remainingOffers.isEmpty,
        availabilitySync: AvailabilitySync.updating,
      ),
    );
    await _callReject(offer.id);
    if (!_isCurrentSession(epoch)) return;
    _isUpdatingStatus = false;
    await refreshNow();
  }

  /// Closes the order out on the backend.
  Future<void> completeActiveOrder({int? orderId}) async {
    final epoch = _sessionEpoch;
    final order = orderId != null
        ? state.findActiveOrder(orderId)
        : state.activeOrder;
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
      final result = await _callDeliver(order.id);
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
    if (_isCurrentSession(epoch)) {
      await refreshNow();
    }
  }

  bool _isCurrentOrder(int epoch, int assignment, int orderId) =>
      _isCurrentSession(epoch) &&
      assignment == _activeOrderEpoch &&
      state.isOrderActive(orderId);

  Future<void> completeShipment(int orderId, int shipmentId) async {
    final targetOrder = state.findActiveOrder(orderId);
    if (targetOrder?.workflow.isLegacy == false) {
      await updateShipmentWorkflow(
        orderId,
        ShipmentAction.deliver,
        shipmentId: shipmentId,
      );
      return;
    }
    final epoch = _sessionEpoch;
    final order = targetOrder;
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
          final current = state.findActiveOrder(orderId)!;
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
          final nextActives = state.activeOrders
              .map((o) => o.id == orderId ? updated : o)
              .toList();
          emit(
            _ready().copyWith(
              activeOrder: nextActives.firstOrNull ?? updated,
              activeOrders: nextActives,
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
    if (_isCurrentSession(epoch) && state.activeOrders.isEmpty) {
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
    final order = state.findActiveOrder(orderId);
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
          final updated = update.merge(state.findActiveOrder(orderId)!);
          _availabilityRevision++;
          final nextActives = state.activeOrders
              .map((o) => o.id == orderId ? updated : o)
              .toList();
          emit(
            _ready().copyWith(
              activeOrder: nextActives.firstOrNull ?? updated,
              activeOrders: nextActives,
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
    final order = state.findActiveOrder(orderId);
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
    final remainingActives = state.activeOrders
        .where((o) => o.id != orderId)
        .toList();
    _activeOrderEpoch++;
    _availabilityRevision++;
    emit(
      _ready().copyWith(
        activeOrder: remainingActives.firstOrNull,
        activeOrders: remainingActives,
        clearActiveOrder: remainingActives.isEmpty,
        completedOrders: _activeOrderStore.readCompleted(),
        isAvailable: false,
        availabilitySync: AvailabilitySync.checking,
      ),
    );
  }

  Future<void> toggleAvailability() async {
    final epoch = _sessionEpoch;
    if (!_isCurrentSession(epoch)) return;
    if (state.activeOrders.isNotEmpty ||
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
    final active = state.findActiveOrder(orderId);
    if (active != null) return active;
    for (final offer in state.availableOffers) {
      if (offer.id == orderId) return offer;
    }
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
      availableOffers: current.availableOffers,
      activeOrder: current.activeOrder,
      activeOrders: current.activeOrders,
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
