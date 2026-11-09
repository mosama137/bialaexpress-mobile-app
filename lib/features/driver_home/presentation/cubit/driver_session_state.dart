import 'package:equatable/equatable.dart';
import '../../domain/entities/captain_order_entity.dart';

enum AvailabilitySync {
  checking,
  checkingAssignment,
  updating,
  confirmed,
  offline,
  failed,
}

abstract class DriverSessionState extends Equatable {
  final CaptainOrderEntity? _availableOffer;
  final List<CaptainOrderEntity>? _availableOffers;
  final CaptainOrderEntity? _activeOrder;
  final List<CaptainOrderEntity>? _activeOrders;
  final List<CaptainOrderEntity> completedOrders;
  final bool isAvailable;
  final AvailabilitySync availabilitySync;

  const DriverSessionState({
    CaptainOrderEntity? availableOffer,
    List<CaptainOrderEntity>? availableOffers,
    CaptainOrderEntity? activeOrder,
    List<CaptainOrderEntity>? activeOrders,
    required this.completedOrders,
    required this.isAvailable,
    this.availabilitySync = AvailabilitySync.confirmed,
  }) : _availableOffer = availableOffer,
       _availableOffers = availableOffers,
       _activeOrder = activeOrder,
       _activeOrders = activeOrders;

  /// The primary order currently offered to this captain (`GET /captain/order`), if any.
  CaptainOrderEntity? get availableOffer =>
      _availableOffer ??
      (_availableOffers != null && _availableOffers.isNotEmpty
          ? _availableOffers.first
          : null);

  List<CaptainOrderEntity> get availableOffers =>
      _availableOffers ??
      (_availableOffer != null ? [_availableOffer] : const []);

  CaptainOrderEntity? get activeOrder =>
      _activeOrder ??
      (_activeOrders != null && _activeOrders.isNotEmpty
          ? _activeOrders.first
          : null);

  List<CaptainOrderEntity> get activeOrders =>
      _activeOrders ?? (_activeOrder != null ? [_activeOrder] : const []);

  bool isOrderActive(int orderId) =>
      activeOrders.any((o) => o.id == orderId) || activeOrder?.id == orderId;

  bool isOrderOffer(int orderId) =>
      !isOrderActive(orderId) &&
      (availableOffers.any((o) => o.id == orderId) ||
          availableOffer?.id == orderId);

  CaptainOrderEntity? findActiveOrder(int orderId) {
    for (final order in activeOrders) {
      if (order.id == orderId) return order;
    }
    if (activeOrder?.id == orderId) return activeOrder;
    return null;
  }

  @override
  List<Object?> get props => [
    availableOffer,
    availableOffers,
    activeOrder,
    activeOrders,
    completedOrders,
    isAvailable,
    availabilitySync,
  ];
}

class DriverSessionInitial extends DriverSessionState {
  const DriverSessionInitial()
    : super(completedOrders: const [], isAvailable: false);
}

class DriverSessionLoading extends DriverSessionState {
  const DriverSessionLoading({
    super.availableOffer,
    super.availableOffers,
    super.activeOrder,
    super.activeOrders,
    required super.completedOrders,
    required super.isAvailable,
    super.availabilitySync,
  });
}

class DriverSessionReady extends DriverSessionState {
  /// Set while an accept call is in flight, so the UI can disable the button.
  final bool isAccepting;
  final bool isDelivering;
  final int? deliveringShipmentId;

  /// One-shot snackbar message (e.g. "this offer is no longer available").
  /// [snackbarToken] changes on every new message — including repeats of the
  /// same text — so `BlocListener` (which compares via Equatable) always
  /// fires instead of missing a second identical message.
  final String? snackbarMessage;
  final int snackbarToken;

  const DriverSessionReady({
    super.availableOffer,
    super.availableOffers,
    super.activeOrder,
    super.activeOrders,
    required super.completedOrders,
    required super.isAvailable,
    super.availabilitySync,
    this.isAccepting = false,
    this.isDelivering = false,
    this.deliveringShipmentId,
    this.snackbarMessage,
    this.snackbarToken = 0,
  });

  DriverSessionReady copyWith({
    CaptainOrderEntity? availableOffer,
    List<CaptainOrderEntity>? availableOffers,
    bool clearAvailableOffer = false,
    CaptainOrderEntity? activeOrder,
    List<CaptainOrderEntity>? activeOrders,
    bool clearActiveOrder = false,
    List<CaptainOrderEntity>? completedOrders,
    bool? isAvailable,
    AvailabilitySync? availabilitySync,
    bool? isAccepting,
    bool? isDelivering,
    int? deliveringShipmentId,
    String? snackbarMessage,
  }) {
    final nextOffers = clearAvailableOffer
        ? const <CaptainOrderEntity>[]
        : (availableOffers ??
              (availableOffer != null
                  ? <CaptainOrderEntity>[availableOffer]
                  : this.availableOffers));
    final nextOffer = clearAvailableOffer
        ? null
        : (availableOffer ?? nextOffers.firstOrNull);
    final nextActives = clearActiveOrder
        ? const <CaptainOrderEntity>[]
        : (activeOrders ??
              (activeOrder != null
                  ? <CaptainOrderEntity>[activeOrder]
                  : this.activeOrders));
    final nextActive = clearActiveOrder
        ? null
        : (activeOrder ?? nextActives.firstOrNull);
    return DriverSessionReady(
      availableOffer: nextOffer,
      availableOffers: nextOffers,
      activeOrder: nextActive,
      activeOrders: nextActives,
      completedOrders: completedOrders ?? this.completedOrders,
      isAvailable: isAvailable ?? this.isAvailable,
      availabilitySync: availabilitySync ?? this.availabilitySync,
      isAccepting: isAccepting ?? this.isAccepting,
      isDelivering: isDelivering ?? this.isDelivering,
      deliveringShipmentId: isDelivering == false
          ? null
          : (deliveringShipmentId ?? this.deliveringShipmentId),
      snackbarMessage: snackbarMessage,
      snackbarToken: snackbarMessage != null
          ? snackbarToken + 1
          : snackbarToken,
    );
  }

  @override
  List<Object?> get props => [
    ...super.props,
    isAccepting,
    isDelivering,
    deliveringShipmentId,
    snackbarToken,
  ];
}

class DriverSessionError extends DriverSessionState {
  final String message;

  const DriverSessionError(
    this.message, {
    super.availableOffer,
    super.availableOffers,
    super.activeOrder,
    super.activeOrders,
    required super.completedOrders,
    required super.isAvailable,
    super.availabilitySync,
  });

  @override
  List<Object?> get props => [...super.props, message];
}
