import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/captain_order_repository.dart';

@injectable
class DeliverOrderUseCase {
  final CaptainOrderRepository _repository;
  DeliverOrderUseCase(this._repository);

  Future<Result<void>> call() => _repository.deliverOrder();
}
