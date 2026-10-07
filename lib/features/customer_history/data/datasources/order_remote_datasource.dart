import 'package:injectable/injectable.dart';
import 'package:dio/dio.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/models/internal_shipment.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/services/coverage_controller.dart';
import '../../../customer_order_details/domain/entities/shop_status_entry.dart';
import '../models/order_list_response_model.dart';

abstract class OrderRemoteDataSource {
  Future<int> createOrder(Map<String, dynamic> body);
  Future<Map<String, dynamic>> createOrderData(Map<String, dynamic> body);
  Future<ShippingVehicleCatalog> shippingVehicles();
  Future<OrderListResponseModel> listOrders({
    int page,
    int limit,
    String? status,
  });
  Future<void> cancelOrder(int orderId);
  Future<int?> checkPromoCode(String promoCode);
  Future<List<ShopStatusEntry>> getShopStatus(int shoppingOrderId);
}

@LazySingleton(as: OrderRemoteDataSource)
class OrderRemoteDataSourceImpl implements OrderRemoteDataSource {
  final ApiClient _apiClient;
  final CoverageController _coverage;
  OrderRemoteDataSourceImpl(this._apiClient, this._coverage);

  @override
  Future<int> createOrder(Map<String, dynamic> body) async {
    return (await createOrderData(body))['orderId'] as int;
  }

  @override
  Future<ShippingVehicleCatalog> shippingVehicles() async {
    final response = await _apiClient.dio.get(
      ApiEndpoints.clientShippingVehicles,
    );
    return ShippingVehicleCatalog.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<Map<String, dynamic>> createOrderData(
    Map<String, dynamic> body,
  ) async {
    final decision = await _coverage.check(fresh: true, prompt: true);
    _coverage.ensureCurrent(decision);
    // Copy rather than adding coordinates to a persisted form/cart payload.
    final payload = Map<String, dynamic>.of(body)..remove('location');
    if (decision.location != null) payload['location'] = decision.location;
    try {
      final response = await _apiClient.dio.post(
        ApiEndpoints.orderClient,
        data: payload,
        options: Options(
          extra: {ApiClient.sessionGenerationKey: decision.generation},
        ),
      );
      final data = response.data['data'] as Map<String, dynamic>;
      _coverage.ensureCurrent(decision);
      return data;
    } on DioException catch (error) {
      _coverage.orderRejected(error, decision.generation);
      rethrow;
    }
  }

  @override
  Future<OrderListResponseModel> listOrders({
    int page = 1,
    int limit = 20,
    String? status,
  }) async {
    final response = await _apiClient.dio.get(
      ApiEndpoints.orderClient,
      queryParameters: {'page': page, 'limit': limit, 'status': ?status},
    );
    return OrderListResponseModel.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<void> cancelOrder(int orderId) async {
    await _apiClient.dio.patch(
      ApiEndpoints.orderClientCancel,
      data: {'orderId': orderId.toString()},
    );
  }

  /// Backend returns `{success, message: 'VALID_PROMOCODE'|'...', data: null}` —
  /// no `isValid` field, and `data` is always null. Validity is `success`.
  @override
  Future<int?> checkPromoCode(String promoCode) async {
    final response = await _apiClient.dio.get(
      ApiEndpoints.clientCheckPromo,
      data: {'promoCode': promoCode},
    );

    if (response.data['success'] == true) {
      final data = response.data['data'];
      if (data != null && data is Map<String, dynamic>) {
        final discount = data['discount'];
        if (discount is num) {
          return discount.toInt();
        }
      }
    }
    return null;
  }

  @override
  Future<List<ShopStatusEntry>> getShopStatus(int shoppingOrderId) async {
    final response = await _apiClient.dio.get(
      ApiEndpoints.clientShopStatus,
      queryParameters: {'shoppingOrderId': shoppingOrderId.toString()},
    );
    final data = response.data['data'];
    if (data is! List) return [];
    return data
        .cast<Map<String, dynamic>>()
        .map(ShopStatusEntry.fromJson)
        .toList();
  }
}
