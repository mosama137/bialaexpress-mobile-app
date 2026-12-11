import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../../customer_history/data/orders_history_store.dart';
import '../../../customer_history/domain/entities/history_order.dart';
import '../../../customer_history/domain/usecases/create_order_usecase.dart';
import 'shipping_state.dart';

@injectable
class ShippingCubit extends Cubit<ShippingState> {
  final OrdersHistoryStore _ordersHistoryStore;
  final CreateOrderUseCase _createOrderUseCase;

  ShippingCubit(this._ordersHistoryStore, this._createOrderUseCase) : super(const ShippingInitial(isOutside: false));

  void init(bool isOutside) {
    emit(ShippingInitial(isOutside: isOutside));
  }

  void toggleShippingType(bool isOutside) {
    emit(ShippingInitial(isOutside: isOutside));
  }

  Future<void> submitShippingRequest({
    required String receiverName,
    required String receiverPhone,
    required String senderName,
    required String senderPhone,
    String? senderAddress,
    String? address,
    String? routeFrom,
    String? routeTo,
    required String shipmentType,
    required String notes,
    required double deliveryCost,
    required double collectedPrice,
    String? promoCode,
  }) async {
    // Last line of defence against a duplicate order: the button disables
    // itself on ShippingLoading, but a fast double-tap or the keyboard's
    // "done" action landing alongside a tap can both arrive before that
    // rebuild — and this request charges the customer.
    if (state is ShippingLoading) return;

    final currentIsOutside = state.isOutside;
    emit(ShippingLoading(isOutside: currentIsOutside));

    final body = {
      'orderType': 'SHIPPING',
      'ShippingType': currentIsOutside ? 'EXTERNAL' : 'INTERNAL',
      'ShipmentType': shipmentType,
      'deliveryCost': deliveryCost.toStringAsFixed(2),
      'collectedPrice': collectedPrice.toStringAsFixed(2),
      if (!currentIsOutside) 'receiverAddress': address,
      if (currentIsOutside) 'from': routeFrom,
      if (currentIsOutside) 'to': routeTo,
      'receiverPhone': receiverPhone,
      'receiverName': receiverName,
      'senderPhone': senderPhone,
      'senderName': senderName,
      if (senderAddress != null && senderAddress.isNotEmpty) 'senderAddress': senderAddress,
      if (notes.isNotEmpty) 'notes': notes,
      if (promoCode != null && promoCode.isNotEmpty) 'promoCode': promoCode,
    };

    final result = await _createOrderUseCase.call(body);
    if (isClosed) return;
    switch (result) {
      case Success(data: final orderId):
        _ordersHistoryStore.addOrder(
          orderId: orderId,
          type: OrderType.shipping,
          totalPrice: deliveryCost,
          details: ShippingOrderDetails(
            receiverName: receiverName,
            receiverPhone: receiverPhone,
            address: address,
            routeFrom: routeFrom,
            routeTo: routeTo,
            shipmentType: shipmentType,
            notes: notes,
            collectionPrice: collectedPrice,
          ),
        );
        emit(ShippingSuccess(isOutside: currentIsOutside));
      case Failure(message: final message):
        emit(ShippingError(message: message, isOutside: currentIsOutside));
    }
  }
}
