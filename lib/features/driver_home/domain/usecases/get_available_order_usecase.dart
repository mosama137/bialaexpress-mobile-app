import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../entities/captain_order_entity.dart';
import '../repositories/captain_order_repository.dart';

@injectable
class GetAvailableOrderUseCase {
  final CaptainOrderRepository _repository;
  GetAvailableOrderUseCase(this._repository);

  Future<Result<CaptainOrderEntity?>> call() => _repository.getAvailableOrder();
}
