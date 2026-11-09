import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../entities/captain_order_entity.dart';
import '../repositories/captain_order_repository.dart';

@injectable
class GetAvailableOrderUseCase {
  final CaptainOrderRepository _repository;
  GetAvailableOrderUseCase(this._repository);

  Future<Result<CaptainOrderEntity?>> call() => _repository.getAvailableOrder();

  Future<Result<List<CaptainOrderEntity>>> getAll() async {
    try {
      final dynamic future = _repository.getAvailableOrders();
      if (future is Future<Result<List<CaptainOrderEntity>>>) {
        return await future;
      }
    } catch (_) {}
    final single = await call();
    return switch (single) {
      Success(data: final order) => Success(order != null ? [order] : const []),
      Failure(message: final message) => Failure(message),
    };
  }
}
