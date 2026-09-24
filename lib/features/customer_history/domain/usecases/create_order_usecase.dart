import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/order_repository.dart';

@injectable
class CreateOrderUseCase {
  final OrderRepository _repository;
  CreateOrderUseCase(this._repository);

  Future<Result<int>> call(Map<String, dynamic> body) => _repository.createOrder(body);
}
