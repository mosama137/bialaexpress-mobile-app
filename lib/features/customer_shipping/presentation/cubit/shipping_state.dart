import 'package:equatable/equatable.dart';

sealed class ShippingState extends Equatable {
  final bool isOutside;

  const ShippingState({required this.isOutside});

  @override
  List<Object?> get props => [isOutside];
}

class ShippingInitial extends ShippingState {
  const ShippingInitial({required super.isOutside});
}

class ShippingLoading extends ShippingState {
  const ShippingLoading({required super.isOutside});
}

class ShippingSuccess extends ShippingState {
  const ShippingSuccess({required super.isOutside});
}

class ShippingError extends ShippingState {
  final String message;

  const ShippingError({required this.message, required super.isOutside});

  @override
  List<Object?> get props => [message, isOutside];
}
