import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/captain_order_repository.dart';

@injectable
class RejectOrderUseCase {
  final CaptainOrderRepository _repository;
  RejectOrderUseCase(this._repository);

  Future<Result<void>> call() => _repository.rejectOrder();
}
