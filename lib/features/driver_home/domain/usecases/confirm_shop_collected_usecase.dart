import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/captain_order_repository.dart';

@injectable
class ConfirmShopCollectedUseCase {
  final CaptainOrderRepository _repository;
  ConfirmShopCollectedUseCase(this._repository);

  Future<Result<String>> call(int shopOrderId, String paidAmount) =>
      _repository.confirmShopCollected(shopOrderId, paidAmount);
}
