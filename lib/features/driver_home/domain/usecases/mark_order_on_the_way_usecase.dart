import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/captain_order_repository.dart';

@injectable
class MarkOrderOnTheWayUseCase {
  final CaptainOrderRepository _repository;
  MarkOrderOnTheWayUseCase(this._repository);

  Future<Result<void>> call({int? orderId}) async {
    if (orderId != null) {
      try {
        final dynamic future = _repository.markOnTheWay(orderId: orderId);
        if (future is Future<Result<void>>) return await future;
      } catch (_) {}
    }
    return _repository.markOnTheWay();
  }
}
