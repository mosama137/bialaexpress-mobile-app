import 'package:injectable/injectable.dart';

import '../../../../core/network/result.dart';
import '../repositories/order_repository.dart';

@injectable
class CheckPromoUseCase {
  final OrderRepository _repository;
  CheckPromoUseCase(this._repository);

  Future<Result<int?>> call(String promoCode) => _repository.checkPromoCode(promoCode);
}
