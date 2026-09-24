import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/order_repository.dart';

@injectable
class CancelOrderUseCase {
  final OrderRepository _repository;
  CancelOrderUseCase(this._repository);

  Future<Result<void>> call(int orderId) => _repository.cancelOrder(orderId);
}
