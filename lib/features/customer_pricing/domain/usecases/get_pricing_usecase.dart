import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../entities/client_pricing.dart';
import '../repositories/pricing_repository.dart';

@injectable
class GetPricingUseCase {
  final PricingRepository _repository;
  GetPricingUseCase(this._repository);

  Future<Result<ClientPricing>> call() => _repository.getPricing();
}
