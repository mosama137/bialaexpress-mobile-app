import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/captain_order_repository.dart';

@injectable
class RejectOrderUseCase {
  final CaptainOrderRepository _repository;
  RejectOrderUseCase(this._repository);

  Future<Result<void>> call({int? orderId}) async {
    if (orderId != null) {
      try {
        final dynamic future = _repository.rejectOrder(orderId: orderId);
        if (future is Future<Result<void>>) return await future;
      } catch (_) {}
    }
    return _repository.rejectOrder();
  }
}
