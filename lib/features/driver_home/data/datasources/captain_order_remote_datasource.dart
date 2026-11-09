import 'package:injectable/injectable.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_endpoints.dart';
import '../models/captain_order_model.dart';
import '../../domain/entities/captain_order_entity.dart';

abstract class CaptainOrderRemoteDataSource {
  Future<AvailableOrderResponseModel> getAvailableOrder();
  Future<AcceptOrderResponseModel> acceptOrder({int? orderId});
  Future<void> rejectOrder({int? orderId});
  Future<void> deliverOrder({int? orderId});
  Future<CaptainShipmentDelivery> deliverShipment(int orderId, int shipmentId);
  Future<CaptainWorkflowUpdate> updateShipmentWorkflow(
    int orderId,
    ShipmentAction action, {
    int? shipmentId,
    String? pickupStatus,
    int? expectedPickupRevision,
    String? reason,
    String? note,
  });
  Future<void> updateStatus(bool isAvailable);
  Future<bool> getStatus();
  Future<String> confirmShopCollected(int shopOrderId, String paidAmount);
  Future<void> markOnTheWay({int? orderId});
}

@LazySingleton(as: CaptainOrderRemoteDataSource)
class CaptainOrderRemoteDataSourceImpl implements CaptainOrderRemoteDataSource {
  final ApiClient _apiClient;
  CaptainOrderRemoteDataSourceImpl(this._apiClient);

  @override
  Future<AvailableOrderResponseModel> getAvailableOrder() async {
    final response = await _apiClient.dio.get(ApiEndpoints.orderCaptain);
    final data = response.data['data'];
    if (data is! Map<String, dynamic>) {
      throw const FormatException('Missing captain assignment');
    }
    return AvailableOrderResponseModel.fromJson(data);
  }

  /// Accepts the specified offered order (or the oldest offer when omitted).
  @override
  Future<AcceptOrderResponseModel> acceptOrder({int? orderId}) async {
    final response = await _apiClient.dio.post(
      ApiEndpoints.captainOrderAccept,
      data: orderId != null ? {'orderId': orderId} : null,
    );
    return AcceptOrderResponseModel.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }

  /// Frees the specified offered order (or the oldest offer when omitted)
  /// back into the unassigned pool.
  @override
  Future<void> rejectOrder({int? orderId}) async {
    await _apiClient.dio.post(
      ApiEndpoints.captainOrderReject,
      data: orderId != null ? {'orderId': orderId} : null,
    );
  }

  /// Closes out the specified in-progress order (or the oldest one when omitted).
  @override
  Future<void> deliverOrder({int? orderId}) async {
    await _apiClient.dio.post(
      ApiEndpoints.captainOrderDelivered,
      data: orderId != null ? {'orderId': orderId} : null,
    );
  }

  @override
  Future<CaptainShipmentDelivery> deliverShipment(
    int orderId,
    int shipmentId,
  ) async {
    final response = await _apiClient.dio.patch(
      '${ApiEndpoints.orderCaptain}/$orderId/shipments/$shipmentId/delivered',
    );
    final data = response.data['data'];
    if (response.data['success'] != true ||
        data is! Map<String, dynamic> ||
        data['orderId'] != orderId ||
        data['shipmentId'] != shipmentId ||
        !['IN_PROGRESS', 'COMPLETED'].contains(data['status'])) {
      throw const FormatException('Invalid shipment delivery response');
    }
    return CaptainShipmentDelivery(
      orderId: orderId,
      shipmentId: shipmentId,
      status: data['status'] as String,
      workflowUpdate:
          data['workflowVersion'] == null || data['workflowVersion'] == 1
          ? null
          : CaptainWorkflowUpdate.fromJson(data),
    );
  }

  @override
  Future<CaptainWorkflowUpdate> updateShipmentWorkflow(
    int orderId,
    ShipmentAction action, {
    int? shipmentId,
    String? pickupStatus,
    int? expectedPickupRevision,
    String? reason,
    String? note,
  }) async {
    if ((action == ShipmentAction.pickup ||
            action == ShipmentAction.finalizePickup) &&
        (expectedPickupRevision == null || expectedPickupRevision < 0)) {
      throw const FormatException('Missing pickup revision');
    }
    final suffix = switch (action) {
      ShipmentAction.pickup => 'shipments/$shipmentId/pickup',
      ShipmentAction.finalizePickup => 'pickup/finalize',
      ShipmentAction.deliver => 'shipments/$shipmentId/delivered',
      ShipmentAction.cancel => 'shipments/$shipmentId/cancelled',
      ShipmentAction.confirmReturns => 'returns/confirm',
    };
    final path = '${ApiEndpoints.orderCaptain}/$orderId/$suffix';
    final data = switch (action) {
      ShipmentAction.pickup => <String, dynamic>{
        'pickupStatus': pickupStatus,
        'expectedPickupRevision': expectedPickupRevision,
      },
      ShipmentAction.finalizePickup => <String, dynamic>{
        'expectedPickupRevision': expectedPickupRevision,
      },
      ShipmentAction.cancel => <String, dynamic>{
        'reason': reason,
        if (note != null && note.trim().isNotEmpty) 'note': note.trim(),
      },
      _ => null,
    };
    final response =
        action == ShipmentAction.finalizePickup ||
            action == ShipmentAction.confirmReturns
        ? await _apiClient.dio.post(path, data: data)
        : await _apiClient.dio.patch(path, data: data);
    final raw = response.data['data'];
    if (response.data['success'] != true ||
        raw is! Map<String, dynamic> ||
        raw['orderId'] != orderId ||
        raw['shipmentId'] != shipmentId) {
      throw const FormatException('Mismatched workflow response');
    }
    return CaptainWorkflowUpdate.fromJson(raw);
  }

  @override
  Future<void> updateStatus(bool isAvailable) async {
    await _apiClient.dio.post(
      ApiEndpoints.captainStatus,
      data: {'currentStatus': isAvailable},
    );
  }

  @override
  Future<bool> getStatus() async {
    final response = await _apiClient.dio.get(ApiEndpoints.captainStatus);
    final data = response.data['data'];
    if (data is! Map<String, dynamic> || data['currentStatus'] is! bool) {
      throw const FormatException('Missing captain availability');
    }
    return data['currentStatus'] as bool;
  }

  @override
  Future<String> confirmShopCollected(
    int shopOrderId,
    String paidAmount,
  ) async {
    final response = await _apiClient.dio.post(
      ApiEndpoints.captainShopStatus,
      data: {'shopOrderId': shopOrderId.toString(), 'paidAmount': paidAmount},
    );
    final data = response.data['data'];
    return data is Map<String, dynamic>
        ? data['status'] as String? ?? 'COMPLETED'
        : 'COMPLETED';
  }

  /// Marks the specified shopping order (or the oldest active one when omitted)
  /// as on the way to the customer.
  @override
  Future<void> markOnTheWay({int? orderId}) async {
    await _apiClient.dio.post(
      ApiEndpoints.captainOrderOnTheWay,
      data: orderId != null ? {'orderId': orderId} : null,
    );
  }
}
