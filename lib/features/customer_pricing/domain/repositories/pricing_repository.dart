import '../../../../core/network/result.dart';
import '../entities/client_pricing.dart';

abstract class PricingRepository {
  Future<Result<ClientPricing>> getPricing();
}
