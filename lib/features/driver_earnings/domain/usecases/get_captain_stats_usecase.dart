import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../entities/captain_stats_entity.dart';
import '../repositories/captain_stats_repository.dart';

@injectable
class GetCaptainStatsUseCase {
  final CaptainStatsRepository _repository;
  GetCaptainStatsUseCase(this._repository);

  Future<Result<List<CaptainStatsPeriod>>> call() => _repository.getStats();
}
