import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../domain/entities/captain_order_entity.dart';
import '../../domain/repositories/captain_order_repository.dart';
import '../datasources/captain_order_remote_datasource.dart';

@LazySingleton(as: CaptainOrderRepository)
class CaptainOrderRepositoryImpl implements CaptainOrderRepository {
  final CaptainOrderRemoteDataSource _remote;
  CaptainOrderRepositoryImpl(this._remote);

  @override
  Future<Result<CaptainOrderEntity?>> getAvailableOrder() async {
    try {
      final response = await _remote.getAvailableOrder();
      return Success(response.order?.toEntity());
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  @override
  Future<Result<List<CaptainOrderEntity>>> getAvailableOrders() async {
    try {
      final response = await _remote.getAvailableOrder();
      if (response.orders.isNotEmpty) {
        return Success(response.orders.map((o) => o.toEntity()).toList());
      }
      final single = response.order?.toEntity();
      return Success(single != null ? [single] : const []);
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  @override
  Future<Result<String>> acceptOrder({int? orderId}) async {
    try {
      final response = await _remote.acceptOrder(orderId: orderId);
      return Success(response.status);
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  @override
  Future<Result<void>> rejectOrder({int? orderId}) async {
    try {
      await _remote.rejectOrder(orderId: orderId);
      return const Success(null);
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  @override
  Future<Result<void>> deliverOrder({int? orderId}) async {
    try {
      await _remote.deliverOrder(orderId: orderId);
      return const Success(null);
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  @override
  Future<Result<CaptainShipmentDelivery>> deliverShipment(
    int orderId,
    int shipmentId,
  ) async {
    try {
      return Success(await _remote.deliverShipment(orderId, shipmentId));
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  @override
  Future<Result<void>> updateStatus(bool isAvailable) async {
    try {
      await _remote.updateStatus(isAvailable);
      return const Success(null);
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  @override
  Future<Result<CaptainWorkflowUpdate>> updateShipmentWorkflow(
    int orderId,
    ShipmentAction action, {
    int? shipmentId,
    String? pickupStatus,
    int? expectedPickupRevision,
    String? reason,
    String? note,
  }) async {
    try {
      return Success(
        await _remote.updateShipmentWorkflow(
          orderId,
          action,
          shipmentId: shipmentId,
          pickupStatus: pickupStatus,
          expectedPickupRevision: expectedPickupRevision,
          reason: reason,
          note: note,
        ),
      );
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  @override
  Future<Result<bool>> getStatus() async {
    try {
      final currentStatus = await _remote.getStatus();
      return Success(currentStatus);
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  @override
  Future<Result<String>> confirmShopCollected(
    int shopOrderId,
    String paidAmount,
  ) async {
    try {
      final status = await _remote.confirmShopCollected(
        shopOrderId,
        paidAmount,
      );
      return Success(status);
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  @override
  Future<Result<void>> markOnTheWay({int? orderId}) async {
    try {
      await _remote.markOnTheWay(orderId: orderId);
      return const Success(null);
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  String _mapError(Object error) {
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        return 'تحقق من اتصال الإنترنت';
      }
      final data = error.response?.data;
      final serverMessage = data is Map ? data['message'] as String? : null;
      // The backend mixes raw English technical strings (e.g. "Order not
      // found") into this field alongside proper Arabic ones — only surface
      // it if it's actually Arabic, otherwise fall through to the generic
      // message below rather than showing English in an Arabic-only UI.
      if (serverMessage != null && _containsArabic(serverMessage)) {
        return serverMessage;
      }
    }
    return 'حدث خطأ غير متوقع، حاول مرة أخرى';
  }

  bool _containsArabic(String text) => RegExp(r'[؀-ۿ]').hasMatch(text);
}
