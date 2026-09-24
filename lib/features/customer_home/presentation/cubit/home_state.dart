import 'package:equatable/equatable.dart';
import '../../../customer_history/domain/entities/history_order.dart';

sealed class HomeState extends Equatable {
  const HomeState();
}

final class HomeInitial extends HomeState {
  const HomeInitial();
  @override
  List<Object?> get props => [];
}

final class HomeLoaded extends HomeState {
  final List<HistoryOrder> activities;

  const HomeLoaded(this.activities);

  @override
  List<Object?> get props => [activities];
}
