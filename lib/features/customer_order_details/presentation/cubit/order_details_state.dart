import 'package:equatable/equatable.dart';
import '../../../customer_history/domain/entities/history_order.dart';

abstract class OrderDetailsState extends Equatable {
  const OrderDetailsState();

  @override
  List<Object?> get props => [];
}

class OrderDetailsInitial extends OrderDetailsState {}

class OrderDetailsLoading extends OrderDetailsState {}

class OrderDetailsSuccess extends OrderDetailsState {
  final HistoryOrder order;
  final DateTime? cachedAt;
  final bool isLocalSnapshot;
  final bool isCancelling;

  const OrderDetailsSuccess(
    this.order, {
    this.cachedAt,
    this.isLocalSnapshot = false,
    this.isCancelling = false,
  });

  OrderDetailsSuccess copyWith({
    HistoryOrder? order,
    DateTime? cachedAt,
    bool? isLocalSnapshot,
    bool? isCancelling,
  }) => OrderDetailsSuccess(
    order ?? this.order,
    cachedAt: cachedAt ?? this.cachedAt,
    isLocalSnapshot: isLocalSnapshot ?? this.isLocalSnapshot,
    isCancelling: isCancelling ?? this.isCancelling,
  );

  @override
  List<Object?> get props => [order, cachedAt, isLocalSnapshot, isCancelling];
}

class OrderDetailsError extends OrderDetailsState {
  final String message;

  const OrderDetailsError(this.message);

  @override
  List<Object?> get props => [message];
}
