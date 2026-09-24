import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/captain_order_repository.dart';

@injectable
class UpdateStatusUseCase {
  final CaptainOrderRepository _repository;
  UpdateStatusUseCase(this._repository);

  Future<Result<void>> call(bool isAvailable) =>
      _repository.updateStatus(isAvailable);
}
