import 'package:dio/dio.dart';

import '../../../core/models/internal_shipment.dart';
import '../../../core/models/shipment_workflow.dart';
import '../../../core/network/map_dio_error.dart';
import '../../../core/network/result.dart';
import '../../customer_history/data/datasources/order_remote_datasource.dart';
import '../../customer_history/data/orders_history_store.dart';
import '../../customer_history/domain/entities/history_order.dart';

/// Outcome of an internal shipping order submission, carrying enough structured
/// context for the UI to navigate or refresh the vehicle catalog without
/// importing Dio or parsing raw HTTP payloads in the widget layer.
sealed class InternalShippingSubmitOutcome {
  const InternalShippingSubmitOutcome();
}

final class InternalShippingSubmitted extends InternalShippingSubmitOutcome {
  const InternalShippingSubmitted(this.order);
  final HistoryOrder? order;
}

final class InternalShippingSubmitFailed extends InternalShippingSubmitOutcome {
  const InternalShippingSubmitFailed({
    required this.message,
    this.receivedConfirmation = false,
    this.shouldRefreshCatalog = false,
  });

  final String message;
  final bool receivedConfirmation;
  final bool shouldRefreshCatalog;
}

/// Encapsulates network transport, response validation, and Dio error mapping
/// for internal shipping so [InternalShippingScreen] stays free of Dio/HTTP.
class InternalShippingService {
  const InternalShippingService(this._remote, this._store);

  final OrderRemoteDataSource _remote;
  final OrdersHistoryStore _store;

  Future<Result<ShippingVehicleCatalog>> loadVehicles() async {
    try {
      return Success(await _remote.shippingVehicles());
    } catch (error) {
      final message =
          error is DioException && error.response?.statusCode == 404
              ? 'الشحن الداخلي الجديد غير متاح حاليًا'
              : 'تعذر تحميل المركبات. ${mapDioError(error)}';
      return Failure(message);
    }
  }

  Future<Result<int?>> checkPromoCode(String code) async {
    try {
      return Success(await _remote.checkPromoCode(code));
    } catch (error) {
      return Failure(mapDioError(error));
    }
  }

  Future<InternalShippingSubmitOutcome> submitOrder({
    required Map<String, dynamic> body,
    required int expectedShipmentCount,
    required bool Function() isCurrentSession,
  }) async {
    var received = false;
    try {
      // No repository retry: an uncertain POST must never silently resend.
      final data = await _remote.createOrderData(body);
      received = true;
      if (!isCurrentSession()) {
        return const InternalShippingSubmitFailed(message: 'انتهت الجلسة');
      }
      final shipments = InternalShipment.parseList(data['shipments']);
      if (shipments.length != expectedShipmentCount ||
          data['type'] != 'SHIPPING' ||
          data['vehicleType'] != body['vehicleType'] ||
          shipments.indexed.any((entry) => entry.$2.sequence != entry.$1 + 1)) {
        throw const FormatException('Invalid creation confirmation');
      }
      final price = moneyCents(data['DeliveryCost'] as String);
      final orderId = data['orderId'] as int;
      _store.addOrder(
        orderId: orderId,
        type: OrderType.shipping,
        totalPrice: price / 100,
        details: ShippingOrderDetails(
          receiverName: shipments.first.receiverName,
          receiverPhone: shipments.first.receiverPhone,
          senderName: body['senderName'] as String,
          senderPhone: body['senderPhone'] as String,
          senderAddress: body['senderAddress'] as String,
          shippingOrderId: data['shippingOrderId'] as int,
          vehicleType: data['vehicleType'] as String,
          workflow: ShipmentWorkflow.fromJson(data),
          parentStatus: 'PENDING',
          shipments: shipments,
        ),
      );
      return InternalShippingSubmitted(_store.detailFor(orderId));
    } catch (error) {
      final code = error is DioException && error.response?.data is Map
          ? (error.response!.data as Map)['error']
          : null;
      final message = received
          ? 'تم استلام التأكيد لكن تعذر عرض التفاصيل. راجع سجل الطلبات قبل إنشاء طلب آخر.'
          : switch (code) {
              'VALIDATION_ERROR' =>
                'تعذر قبول بيانات الطلب. راجع بيانات الشحنات والمبالغ وكود الخصم.',
              'UNAVAILABLE_CAPTAINS' =>
                'تعذر تأكيد الطلب. راجع سجل الطلبات قبل المحاولة مجددًا.',
              _ => mapDioError(error),
            };
      return InternalShippingSubmitFailed(
        message: message,
        receivedConfirmation: received,
        shouldRefreshCatalog: !received &&
            (code == 'UNAVAILABLE_VEHICLE' ||
                code == 'INTERNAL_SHIPMENTS_DISABLED'),
      );
    }
  }
}
