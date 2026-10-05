import 'package:injectable/injectable.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_endpoints.dart';
import '../models/captain_order_model.dart';
import '../../domain/entities/captain_order_entity.dart';

abstract class CaptainOrderRemoteDataSource {
  Future<AvailableOrderResponseModel> getAvailableOrder();
  Future<AcceptOrderResponseModel> acceptOrder();
  Future<void> rejectOrder();
  Future<void> deliverOrder();
  Future<CaptainShipmentDelivery> deliverShipment(int orderId, int shipmentId);
  Future<void> updateStatus(bool isAvailable);
  Future<bool> getStatus();
  Future<String> confirmShopCollected(int shopOrderId);
  Future<void> markOnTheWay();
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

  /// Takes no body — the backend accepts whichever order is currently offered to this captain.
  @override
  Future<AcceptOrderResponseModel> acceptOrder() async {
    final response = await _apiClient.dio.post(ApiEndpoints.captainOrderAccept);
    return AcceptOrderResponseModel.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }

  /// Takes no body — frees whichever order is currently offered to this
  /// captain back into the unassigned pool. It does NOT itself hand the order
  /// to another captain: a new captain only gets it once `/admin/workers/1`
  /// sweeps and reassigns it (run on the admin panel's 30s timer while a
  /// panel is open, or manually). See CAPTAIN_ORDER_FLOW_ISSUES.md.
  @override
  Future<void> rejectOrder() async {
    await _apiClient.dio.post(ApiEndpoints.captainOrderReject);
  }

  /// Takes no body — closes out whichever order this captain is delivering.
  @override
  Future<void> deliverOrder() async {
    await _apiClient.dio.post(ApiEndpoints.captainOrderDelivered);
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
    );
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
  Future<String> confirmShopCollected(int shopOrderId) async {
    final response = await _apiClient.dio.post(
      ApiEndpoints.captainShopStatus,
      data: {'shopOrderId': shopOrderId.toString()},
    );
    final data = response.data['data'];
    return data is Map<String, dynamic>
        ? data['status'] as String? ?? 'COMPLETED'
        : 'COMPLETED';
  }

  /// Takes no body — marks whichever shopping order this captain has fully
  /// collected as on the way to the customer.
  @override
  Future<void> markOnTheWay() async {
    await _apiClient.dio.post(ApiEndpoints.captainOrderOnTheWay);
  }
}
