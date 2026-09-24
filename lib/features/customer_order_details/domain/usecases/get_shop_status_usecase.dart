import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../../customer_history/domain/repositories/order_repository.dart';
import '../entities/shop_status_entry.dart';

@injectable
class GetShopStatusUseCase {
  final OrderRepository _repository;
  GetShopStatusUseCase(this._repository);

  Future<Result<List<ShopStatusEntry>>> call(int shoppingOrderId) =>
      _repository.getShopStatus(shoppingOrderId);
}
