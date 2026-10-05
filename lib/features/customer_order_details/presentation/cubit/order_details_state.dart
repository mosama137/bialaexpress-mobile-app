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

  const OrderDetailsSuccess(
    this.order, {
    this.cachedAt,
    this.isLocalSnapshot = false,
  });

  @override
  List<Object?> get props => [order, cachedAt, isLocalSnapshot];
}

class OrderDetailsError extends OrderDetailsState {
  final String message;

  const OrderDetailsError(this.message);

  @override
  List<Object?> get props => [message];
}
