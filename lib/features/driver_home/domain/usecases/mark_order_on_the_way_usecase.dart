import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/captain_order_repository.dart';

@injectable
class MarkOrderOnTheWayUseCase {
  final CaptainOrderRepository _repository;
  MarkOrderOnTheWayUseCase(this._repository);

  Future<Result<void>> call() => _repository.markOnTheWay();
}
