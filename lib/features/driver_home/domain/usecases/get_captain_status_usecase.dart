import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/captain_order_repository.dart';

@injectable
class GetCaptainStatusUseCase {
  final CaptainOrderRepository _repository;
  GetCaptainStatusUseCase(this._repository);

  Future<Result<bool>> call() => _repository.getStatus();
}
