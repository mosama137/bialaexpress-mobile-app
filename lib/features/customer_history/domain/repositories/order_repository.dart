import '../../../../core/network/result.dart';
import '../../../customer_order_details/domain/entities/shop_status_entry.dart';
import '../entities/remote_order_summary.dart';

abstract class OrderRepository {
  Future<Result<int>> createOrder(Map<String, dynamic> body);
  Future<Result<List<RemoteOrderSummary>>> listOrders({
    int page,
    int limit,
    String? status,
  });
  Future<Result<void>> cancelOrder(int orderId);

  /// True when [promoCode] is a valid, currently-usable promo code.
  Future<Result<int?>> checkPromoCode(String promoCode);

  /// Per-shop collection status (PENDING/COMPLETED) for a SHOPPING order.
  Future<Result<List<ShopStatusEntry>>> getShopStatus(int shoppingOrderId);
}
