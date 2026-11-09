import '../../../../core/network/result.dart';
import '../entities/captain_order_entity.dart';

abstract class CaptainOrderRepository {
  /// Returns the single order currently offered to this captain, or null when there is none.
  Future<Result<CaptainOrderEntity?>> getAvailableOrder();

  /// Returns all active and pending orders currently assigned to this captain.
  Future<Result<List<CaptainOrderEntity>>> getAvailableOrders();

  /// Accepts the currently offered order; returns its new status ('IN_PROGRESS').
  Future<Result<String>> acceptOrder({int? orderId});

  /// Rejects the currently offered order; the backend reassigns it.
  Future<Result<void>> rejectOrder({int? orderId});

  /// Marks the captain's in-progress order delivered.
  Future<Result<void>> deliverOrder({int? orderId});
  Future<Result<CaptainWorkflowUpdate>> updateShipmentWorkflow(
    int orderId,
    ShipmentAction action, {
    int? shipmentId,
    String? pickupStatus,
    int? expectedPickupRevision,
    String? reason,
    String? note,
  });
  Future<Result<CaptainShipmentDelivery>> deliverShipment(
    int orderId,
    int shipmentId,
  );

  /// Sets whether the captain is available to receive new order offers.
  Future<Result<void>> updateStatus(bool isAvailable);

  /// Reads whether the captain is currently available to receive new order
  /// offers, as tracked by the backend (kept in sync by accept/deliver/cancel).
  Future<Result<bool>> getStatus();

  /// Confirms the captain has collected the order from a shop; returns the new status ('COMPLETED').
  Future<Result<String>> confirmShopCollected(
    int shopOrderId,
    String paidAmount,
  );

  /// Marks a fully-collected shopping order as on the way to the customer.
  Future<Result<void>> markOnTheWay({int? orderId});
}
