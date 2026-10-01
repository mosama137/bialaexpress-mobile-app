import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/network/connectivity_cubit.dart';
import '../../../../core/network/result.dart';
import '../../../../core/services/storage_service.dart';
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

  /// Foreground reconciliation of availability and the current assignment.
  static const pollInterval = Duration(seconds: 30);
  Timer? _pollTimer;

  /// Order ids whose accept just failed, with when that happened. A backend
  /// data bug (assignment sometimes written against the wrong captain id —
  /// see CAPTAIN_ORDER_FLOW_ISSUES.md §3) can make `GET /captain/order` keep
  /// handing back the same order this captain can never actually accept.
  /// Without this, that's an infinite nag loop: offer → accept fails → next
  /// poll (30s) → same offer → fails again. Suppress a just-failed id from
  /// being shown again for a cooldown, so it only resurfaces occasionally in
  /// case the backend/admin fixes the assignment in the meantime.
  static const _failedOfferCooldown = Duration(seconds: 30);
  final Map<int, DateTime> _recentlyFailedOfferIds = {};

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
        activeOrder: cachedActive,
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
          if (state.availabilitySync == AvailabilitySync.checkingAssignment) {
            emit(
              _ready().copyWith(availabilitySync: AvailabilitySync.confirmed),
            );
          }
          return; // still ours — nothing changed.
        }
      case Failure():
        // Failed reads cannot establish that a cached assignment was removed.
        emit(_ready().copyWith(availabilitySync: AvailabilitySync.failed));
        return;
    }

    await _releaseStaleOrder(epoch);
  }

  /// Public entry point for screens that mutate the active order through
  /// their own usecases instead of going through this cubit (shop-collect,
  /// on-the-way) — call this when such a call fails. A rejection there is
  /// the most reliable signal available that the order isn't actually the
  /// captain's anymore (admin cancelled/reassigned it while this screen was
  /// open, or between polls), since `GET /captain/order` alone can't tell a
  /// genuinely-still-assigned order apart from one that was pulled and
  /// handed straight back — see `_checkStillAssigned`. A false trigger from
  /// a plain network blip is a bounded annoyance (the same order simply
  /// reappears as an offer to re-accept), not a stuck captain, which is the
  /// worse failure mode this replaces.
  Future<void> releaseInvalidOrder() => _releaseStaleOrder(_sessionEpoch);

  /// Reconcile availability after releasing a stale local assignment.
  Future<void> _releaseStaleOrder(int epoch) async {
    if (!_isCurrentSession(epoch)) return;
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
    _pollTimer?.cancel();
    _pollTimer = null;
    _recentlyFailedOfferIds.clear();
    if (!isClosed) emit(const DriverSessionInitial());
  }

  /// A reserved assignment sets availability false, so read orders even then.
  Future<void> refreshAvailableOrder() async {
    final epoch = _sessionEpoch;
    if (!_isCurrentSession(epoch)) return;
    if (state.activeOrder != null ||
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
        final offer = order != null && _isRecentlyFailedOffer(order.id)
            ? null
            : order;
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
    if (!_isCurrentSession(epoch)) return;
    final revision = ++_availabilityRevision;
    await _activeOrderStore.save(order);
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

    switch (result) {
      case Success(data: final status):
        // Backend returns only {orderId, status}, so the accepted order is the
        // offer we already hold, re-stamped with its new status.
        await _resumeAsActiveOrder(offer.copyWith(status: status), epoch);
        if (!_isCurrentSession(epoch)) return;
        emit(_ready().copyWith(isAccepting: false));
      case Failure():
        // `GET /captain/order` never sends `status` on the path that's meant
        // to signal reinstall-recovery (confirmed live — see
        // _checkStillAssigned), so refreshAvailableOrder's `isInProgress`
        // branch that's supposed to catch "this is already my order" upstream
        // never fires, and a genuinely-already-mine order reaches here as a
        // failed Accept instead. Before treating this as a stale offer, check
        // whether the backend is still handing back this exact order — a
        // truly taken/cancelled offer would stop reappearing, so an identical
        // repeat is the only signal available that it's already ours.
        final recheck = await _getAvailableOrder();
        if (!_isCurrentSession(epoch)) return;
        if (recheck case Success(
          data: final stillOffered,
        ) when stillOffered != null && stillOffered.id == offer.id) {
          await _resumeAsActiveOrder(stillOffered, epoch);
          if (!_isCurrentSession(epoch)) return;
          emit(_ready().copyWith(isAccepting: false));
          return;
        }

        // Genuinely stale (most commonly: the client cancelled it, or another
        // captain grabbed it first) — don't trap the captain behind a
        // blocking error screen requiring a manual pull-to-refresh. Clear it,
        // tell them what happened via a snackbar, and let the next poll find
        // whatever's actually available now.
        _recentlyFailedOfferIds[offer.id] = DateTime.now();
        // Best-effort: ask the backend to move this order along instead of
        // re-offering the exact same one every poll. Ignored if it fails —
        // the local cooldown above is what actually stops the nag loop.
        await _rejectOrder();
        if (!_isCurrentSession(epoch)) return;
        emit(
          _ready().copyWith(
            clearAvailableOffer: true,
            isAccepting: false,
            snackbarMessage:
                'لم يعد هذا الطلب متاحًا، قد يكون تم إلغاؤه من قبل العميل',
          ),
        );
        await refreshNow();
    }
  }

  bool _isRecentlyFailedOffer(int orderId) {
    final failedAt = _recentlyFailedOfferIds[orderId];
    if (failedAt == null) return false;
    if (DateTime.now().difference(failedAt) > _failedOfferCooldown) {
      _recentlyFailedOfferIds.remove(orderId);
      return false;
    }
    return true;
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
    if (!_isCurrentSession(epoch)) return;
    if (state.activeOrder == null) return;
    _availabilityRevision++;

    final result = await _deliverOrder();
    if (!_isCurrentSession(epoch)) return;

    if (result case Failure()) {
      // Same reasoning as the shop-collect/on-the-way screens: a rejection
      // here is the strongest available signal that this order isn't
      // actually the captain's anymore (admin cancel/reassign), and leaving
      // it in place just traps the captain on a delivery they can never
      // confirm. If this was really a transient blip instead, the order
      // resurfaces as an offer on the next poll and the captain re-accepts —
      // recoverable, unlike being stuck.
      await _releaseStaleOrder(epoch);
      return;
    }

    await _activeOrderStore.complete(
      isCurrentSession: () => _isCurrentSession(epoch),
    );
    if (!_isCurrentSession(epoch)) return;
    _availabilityRevision++;
    emit(
      _ready().copyWith(
        clearActiveOrder: true,
        completedOrders: _activeOrderStore.readCompleted(),
        isAvailable: false,
        availabilitySync: AvailabilitySync.checking,
      ),
    );
    await refreshNow();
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
