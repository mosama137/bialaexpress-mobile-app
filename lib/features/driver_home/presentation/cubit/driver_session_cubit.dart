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

  /// 10s while idle and available. Paired with the admin panel's 30s
  /// reassignment sweep, a new order surfaces within ~10s of being assigned.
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

  /// Consecutive failed `_checkStillAssigned` polls. The backend sometimes
  /// returns a hard error from `GET /captain/order` instead of a clean read
  /// once a captain's status/assignment has gone sideways (e.g. after an
  /// admin reassign that didn't restore their `currentStatus`) — a single
  /// failure must not release a genuinely busy captain over one network
  /// blip, but failures that keep repeating are themselves the signal that
  /// something is wrong. Reset to 0 on every successful read.
  static const _staleCheckFailureLimit = 2;
  int _staleCheckFailures = 0;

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

  /// Going offline while available: there's no connection to poll or accept
  /// offers with, so pause the poll and force the toggle off locally — no
  /// backend call (there's nothing to make it with). Deliberately does NOT
  /// auto-resume availability on reconnect; the captain must manually
  /// re-toggle, same as after any other reason they went unavailable.
  void _onConnectivityChanged(ConnectivityState connectivityState) {
    if (!_isCurrentSession(_sessionEpoch)) return;
    if (connectivityState is! ConnectivityOffline) return;
    if (!state.isAvailable) return;
    _pollTimer?.cancel();
    emit(
      _ready().copyWith(
        isAvailable: false,
        clearAvailableOffer: true,
        snackbarMessage: 'تم إيقاف التوفر تلقائيًا لفقدان الاتصال',
      ),
    );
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

  /// Restores any accepted order from local storage, then starts polling for offers.
  ///
  /// Reasserts the last-known toggle state on launch rather than trusting the
  /// cache blindly — if the app was killed mid-toggle the backend may not
  /// have recorded it. (`GET /captain/status` — see `_releaseStaleOrder` — is
  /// used to resync after an order ends, but re-pushing the local toggle on
  /// launch is simpler than reading it back and matches what the admin
  /// dashboard expects to see from an app that says it's online.)
  void init() {
    if (isClosed ||
        _storage.isLoggingOut ||
        _storage.getUserRole() != 'driver') {
      return;
    }
    _sessionEpoch++;
    _sessionGeneration = _storage.sessionGeneration;
    final cachedActive = _activeOrderStore.read();
    final lastAvailable =
        cachedActive == null && _activeOrderStore.readIsAvailable();
    emit(
      DriverSessionReady(
        activeOrder: cachedActive,
        completedOrders: _activeOrderStore.readCompleted(),
        isAvailable: lastAvailable,
      ),
    );
    refreshAvailableOrder();
    _startPolling();
  }

  void _startPolling() {
    if (!_isCurrentSession(_sessionEpoch)) return;
    _pollTimer?.cancel();
    _pollTimer = Timer.periodic(pollInterval, (_) => _pollTick());
  }

  /// While delivering, poll for whether the captain still actually holds
  /// their order instead of the offer feed — there is nothing to offer a busy
  /// captain. This is also the only signal this app gets that the admin panel
  /// cancelled or reassigned the captain's current order: nothing pushes that
  /// to the app, so it surfaces here on the next tick.
  ///
  /// `GET /captain/order` is the detector: per `_resumeAsActiveOrder`, the
  /// backend hands back this captain's own IN_PROGRESS order through the same
  /// endpoint used for fresh offers — so its *absence* here, while we still
  /// hold one locally, means the backend no longer has it assigned to us.
  /// `GET /captain/status` is a separate, reliable read of whether the
  /// captain is currently allowed to receive new orders (it *is* kept in
  /// sync by accept/deliver/cancel/reassign on the backend) — `_releaseStaleOrder`
  /// reads it once the order is confirmed gone, instead of guessing.
  Future<void> _pollTick() async {
    if (!_isCurrentSession(_sessionEpoch)) return;
    if (state.activeOrder != null) {
      await _checkStillAssigned();
    } else {
      await refreshAvailableOrder();
    }
  }

  /// Manual pull-to-refresh entry point — same check the 30s poll does
  /// (still-assigned while active, or a fresh offer otherwise), just
  /// on-demand so a captain can check sooner than the poll interval for an
  /// admin cancel/reassign instead of waiting up to 30s.
  Future<void> refreshNow() => _pollTick();

  Future<void> _checkStillAssigned() async {
    final epoch = _sessionEpoch;
    if (!_isCurrentSession(epoch)) return;
    final activeOrder = state.activeOrder;
    if (activeOrder == null) return;

    final result = await _getAvailableOrder();
    if (!_isCurrentSession(epoch)) return;

    switch (result) {
      case Success(data: final order):
        // Same id AND still IN_PROGRESS means genuinely ours. Same id but
        // back to PENDING means an admin pulled it and it looped straight
        // back to this captain (single-captain pool) — fall through and
        // release so it goes through a fresh Accept instead of staying
        // silently "active" on an order that's actually up for grabs again.
        if (order != null && order.id == activeOrder.id && order.isInProgress) {
          _staleCheckFailures = 0;
          return; // still ours — nothing changed.
        }
      case Failure():
        // The backend can return a hard error here instead of a clean read
        // once this captain's assignment has gone sideways — most often
        // exactly the reassigned-but-currentStatus-never-restored state this
        // whole check exists to catch. One failure is still treated as a
        // blip (must not free a genuinely busy captain over a network hiccup
        // mid-delivery), but repeats stop being a coincidence: release
        // instead of leaving the captain stuck indefinitely on dead state.
        _staleCheckFailures++;
        if (_staleCheckFailures < _staleCheckFailureLimit) return;
    }

    _staleCheckFailures = 0;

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

  /// The order was pulled out from under the captain (admin cancel/reassign).
  /// Doesn't guess whether the captain should be available again — reads the
  /// backend's own `currentStatus` (kept accurate: cancel sets it `true`,
  /// reassign deliberately leaves it `false` so the captain must reactivate
  /// manually) and mirrors that locally instead of forcing a value.
  Future<void> _releaseStaleOrder(int epoch) async {
    if (!_isCurrentSession(epoch)) return;
    await _activeOrderStore.clearActive();
    if (!_isCurrentSession(epoch)) return;
    final statusResult = await _getStatus();
    if (!_isCurrentSession(epoch)) return;

    final (isAvailable, message) = switch (statusResult) {
      Success(data: true) => (
        true,
        'تم إلغاء طلبك الحالي من الإدارة، يمكنك استقبال طلبات جديدة الآن',
      ),
      Success(data: false) => (
        false,
        'تم إعادة إسناد طلبك من الإدارة، أنت الآن غير متاح — فعّل حالتك لاستقبال طلبات جديدة',
      ),
      Failure() => (
        false,
        'تغيرت حالة طلبك الحالي، تحقق من حالة التوفر الخاصة بك',
      ),
    };

    await _activeOrderStore.saveIsAvailable(isAvailable);
    if (!_isCurrentSession(epoch)) return;
    emit(
      _ready().copyWith(
        clearActiveOrder: true,
        isAvailable: isAvailable,
        clearAvailableOffer: !isAvailable,
        snackbarMessage: message,
      ),
    );
    if (isAvailable) {
      await refreshAvailableOrder();
    }
  }

  /// Stops polling and drops all in-memory session data. Needed because this
  /// cubit is a singleton — without it, the next captain to sign in on the same
  /// device would inherit the previous one's orders.
  void reset() {
    _sessionEpoch++;
    _sessionGeneration = null;
    _pollTimer?.cancel();
    _pollTimer = null;
    _staleCheckFailures = 0;
    _recentlyFailedOfferIds.clear();
    if (!isClosed) emit(const DriverSessionInitial());
  }

  /// Fetches the currently offered order. Skipped while the captain is busy or
  /// offline — there is nothing to offer them in either case.
  Future<void> refreshAvailableOrder() async {
    final epoch = _sessionEpoch;
    if (!_isCurrentSession(epoch)) return;
    if (state.activeOrder != null || !state.isAvailable) return;

    final result = await _getAvailableOrder();
    if (!_isCurrentSession(epoch)) return;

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
        if (order != null && _isRecentlyFailedOffer(order.id)) {
          emit(_ready().copyWith(clearAvailableOffer: true));
          return;
        }
        emit(
          _ready().copyWith(
            availableOffer: order,
            clearAvailableOffer: order == null,
          ),
        );
      case Failure():
        // The backend sometimes returns a client-facing error message here
        // (meant for order creation, not this polling endpoint) instead of a
        // clean "nothing available" signal — polling retries every
        // [pollInterval] regardless, so surfacing it as a hard error is both
        // wrong and unnecessary. Treat it the same as "no offer right now".
        emit(_ready().copyWith(clearAvailableOffer: true));
    }
  }

  Future<void> _resumeAsActiveOrder(CaptainOrderEntity order, int epoch) async {
    if (!_isCurrentSession(epoch)) return;
    await _activeOrderStore.save(order);
    if (!_isCurrentSession(epoch)) return;
    await _activeOrderStore.saveIsAvailable(false);
    if (!_isCurrentSession(epoch)) return;
    emit(
      _ready().copyWith(
        activeOrder: order,
        clearAvailableOffer: true,
        isAvailable: false,
      ),
    );
  }

  Future<void> acceptCurrentOffer() async {
    final epoch = _sessionEpoch;
    if (!_isCurrentSession(epoch)) return;
    final offer = state.availableOffer;
    if (offer == null || state.activeOrder != null) return;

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
        unawaited(_rejectOrder());
        emit(
          _ready().copyWith(
            clearAvailableOffer: true,
            isAccepting: false,
            snackbarMessage:
                'لم يعد هذا الطلب متاحًا، قد يكون تم إلغاؤه من قبل العميل',
          ),
        );
        await refreshAvailableOrder();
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
    if (offer == null) return;

    emit(_ready().copyWith(clearAvailableOffer: true));
    await _rejectOrder();
    if (!_isCurrentSession(epoch)) return;
    await refreshAvailableOrder();
  }

  /// Closes the order out on the backend.
  Future<void> completeActiveOrder() async {
    final epoch = _sessionEpoch;
    if (!_isCurrentSession(epoch)) return;
    if (state.activeOrder == null) return;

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
    await _activeOrderStore.saveIsAvailable(true);
    if (!_isCurrentSession(epoch)) return;
    emit(
      _ready().copyWith(
        clearActiveOrder: true,
        completedOrders: _activeOrderStore.readCompleted(),
        isAvailable: true,
      ),
    );
    await refreshAvailableOrder();
  }

  Future<void> toggleAvailability() async {
    final epoch = _sessionEpoch;
    if (!_isCurrentSession(epoch)) return;
    if (state.activeOrder != null) return; // locked while delivering
    final nowAvailable = !state.isAvailable;
    emit(
      _ready().copyWith(
        isAvailable: nowAvailable,
        clearAvailableOffer: !nowAvailable,
      ),
    );
    final result = await _updateStatus(nowAvailable);
    if (!_isCurrentSession(epoch)) return;

    if (result case Failure(message: final message)) {
      // Revert — the backend never recorded the new status, so the admin
      // panel/other captains still see the old one.
      emit(
        DriverSessionError(
          message,
          activeOrder: state.activeOrder,
          completedOrders: state.completedOrders,
          isAvailable: !nowAvailable,
        ),
      );
      return;
    }

    await _activeOrderStore.saveIsAvailable(nowAvailable);
    if (!_isCurrentSession(epoch)) return;
    if (nowAvailable) {
      refreshAvailableOrder();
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
    );
  }

  @override
  Future<void> close() {
    _pollTimer?.cancel();
    _connectivitySub?.cancel();
    return super.close();
  }
}
