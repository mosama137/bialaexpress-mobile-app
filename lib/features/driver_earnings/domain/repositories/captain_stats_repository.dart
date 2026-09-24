import '../../../../core/network/result.dart';
import '../entities/captain_stats_entity.dart';

abstract class CaptainStatsRepository {
  /// Returns the captain's earnings/order counts broken down by period (today/yesterday/this_week).
  Future<Result<List<CaptainStatsPeriod>>> getStats();
}
