import 'package:equatable/equatable.dart';
import '../../domain/entities/captain_stats_entity.dart';

sealed class DriverStatsState extends Equatable {
  const DriverStatsState();

  @override
  List<Object?> get props => [];
}

class DriverStatsLoading extends DriverStatsState {
  const DriverStatsLoading();
}

class DriverStatsLoaded extends DriverStatsState {
  final List<CaptainStatsPeriod> stats;
  final DateTime? cachedAt;
  const DriverStatsLoaded(this.stats, {this.cachedAt});

  @override
  List<Object?> get props => [stats, cachedAt];
}

class DriverStatsError extends DriverStatsState {
  final String message;
  const DriverStatsError(this.message);

  @override
  List<Object?> get props => [message];
}
