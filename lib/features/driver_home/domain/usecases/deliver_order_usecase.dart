import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/captain_order_repository.dart';
import '../entities/captain_order_entity.dart';

@injectable
class DeliverOrderUseCase {
  final CaptainOrderRepository _repository;
  DeliverOrderUseCase(this._repository);

  Future<Result<void>> call() => _repository.deliverOrder();

  Future<Result<CaptainShipmentDelivery>> deliverShipment(
    int orderId,
    int shipmentId,
  ) => _repository.deliverShipment(orderId, shipmentId);
}
