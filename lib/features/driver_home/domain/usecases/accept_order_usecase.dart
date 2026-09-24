import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/captain_order_repository.dart';

@injectable
class AcceptOrderUseCase {
  final CaptainOrderRepository _repository;
  AcceptOrderUseCase(this._repository);

  Future<Result<String>> call() => _repository.acceptOrder();
}
