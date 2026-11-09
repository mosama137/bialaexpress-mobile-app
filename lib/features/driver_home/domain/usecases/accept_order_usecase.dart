import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/captain_order_repository.dart';

@injectable
class AcceptOrderUseCase {
  final CaptainOrderRepository _repository;
  AcceptOrderUseCase(this._repository);

  Future<Result<String>> call({int? orderId}) async {
    if (orderId != null) {
      try {
        final dynamic future = _repository.acceptOrder(orderId: orderId);
        if (future is Future<Result<String>>) return await future;
      } catch (_) {}
    }
    return _repository.acceptOrder();
  }
}
