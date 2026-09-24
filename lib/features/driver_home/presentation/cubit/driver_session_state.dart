import 'package:equatable/equatable.dart';
import '../../domain/entities/captain_order_entity.dart';

abstract class DriverSessionState extends Equatable {
  /// The single order currently offered to this captain (`GET /captain/order`), if any.
  final CaptainOrderEntity? availableOffer;
  final CaptainOrderEntity? activeOrder;
  final List<CaptainOrderEntity> completedOrders;
  final bool isAvailable;

  const DriverSessionState({
    this.availableOffer,
    this.activeOrder,
    required this.completedOrders,
    required this.isAvailable,
  });

  @override
  List<Object?> get props => [
    availableOffer,
    activeOrder,
    completedOrders,
    isAvailable,
  ];
}

class DriverSessionInitial extends DriverSessionState {
  const DriverSessionInitial()
    : super(completedOrders: const [], isAvailable: false);
}

class DriverSessionLoading extends DriverSessionState {
  const DriverSessionLoading({
    super.availableOffer,
    super.activeOrder,
    required super.completedOrders,
    required super.isAvailable,
  });
}

class DriverSessionReady extends DriverSessionState {
  /// Set while an accept call is in flight, so the UI can disable the button.
  final bool isAccepting;

  /// One-shot snackbar message (e.g. "this offer is no longer available").
  /// [snackbarToken] changes on every new message — including repeats of the
  /// same text — so `BlocListener` (which compares via Equatable) always
  /// fires instead of missing a second identical message.
  final String? snackbarMessage;
  final int snackbarToken;

  const DriverSessionReady({
    super.availableOffer,
    super.activeOrder,
    required super.completedOrders,
    required super.isAvailable,
    this.isAccepting = false,
    this.snackbarMessage,
    this.snackbarToken = 0,
  });

  DriverSessionReady copyWith({
    CaptainOrderEntity? availableOffer,
    bool clearAvailableOffer = false,
    CaptainOrderEntity? activeOrder,
    bool clearActiveOrder = false,
    List<CaptainOrderEntity>? completedOrders,
    bool? isAvailable,
    bool? isAccepting,
    String? snackbarMessage,
  }) {
    return DriverSessionReady(
      availableOffer: clearAvailableOffer
          ? null
          : (availableOffer ?? this.availableOffer),
      activeOrder: clearActiveOrder ? null : (activeOrder ?? this.activeOrder),
      completedOrders: completedOrders ?? this.completedOrders,
      isAvailable: isAvailable ?? this.isAvailable,
      isAccepting: isAccepting ?? this.isAccepting,
      snackbarMessage: snackbarMessage,
      snackbarToken: snackbarMessage != null
          ? snackbarToken + 1
          : snackbarToken,
    );
  }

  @override
  List<Object?> get props => [...super.props, isAccepting, snackbarToken];
}

class DriverSessionError extends DriverSessionState {
  final String message;

  const DriverSessionError(
    this.message, {
    super.availableOffer,
    super.activeOrder,
    required super.completedOrders,
    required super.isAvailable,
  });

  @override
  List<Object?> get props => [...super.props, message];
}
