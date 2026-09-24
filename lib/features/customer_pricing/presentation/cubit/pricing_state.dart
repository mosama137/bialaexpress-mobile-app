import 'package:equatable/equatable.dart';
import '../../domain/entities/client_pricing.dart';

sealed class PricingState extends Equatable {
  const PricingState();
  @override
  List<Object?> get props => [];
}

class PricingInitial extends PricingState {}

class PricingLoading extends PricingState {}

class PricingLoaded extends PricingState {
  final ClientPricing pricing;
  const PricingLoaded(this.pricing);
  @override
  List<Object?> get props => [pricing];
}

class PricingError extends PricingState {
  final String message;
  const PricingError(this.message);
  @override
  List<Object?> get props => [message];
}
