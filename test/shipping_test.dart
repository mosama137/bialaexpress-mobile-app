import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';
import 'package:tawseel/features/customer_history/domain/repositories/order_repository.dart';
import 'package:tawseel/features/customer_history/domain/usecases/create_order_usecase.dart';
import 'package:tawseel/features/customer_order_details/domain/entities/shop_status_entry.dart';
import 'package:tawseel/features/customer_shipping/presentation/cubit/shipping_cubit.dart';
import 'package:tawseel/features/customer_shipping/presentation/cubit/shipping_state.dart';

/// Never actually called by the kept tests below — they only exercise the
/// type-toggle logic, which doesn't hit CreateOrderUseCase.
class FakeOrderRepository implements OrderRepository {
  @override
  Future<Result<int>> createOrder(Map<String, dynamic> body) => throw UnimplementedError();

  @override
  Future<Result<List<RemoteOrderSummary>>> listOrders({int page = 1, int limit = 20}) => throw UnimplementedError();

  @override
  Future<Result<void>> cancelOrder(int orderId) => throw UnimplementedError();

  @override
  Future<Result<int>> checkPromoCode(String promoCode) => throw UnimplementedError();

  @override
  Future<Result<List<ShopStatusEntry>>> getShopStatus(int shoppingOrderId) => throw UnimplementedError();
}

late SharedPreferences _prefs;

ShippingCubit _buildCubit() => ShippingCubit(OrdersHistoryStore(_prefs), CreateOrderUseCase(FakeOrderRepository()));

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
  });

  group('ShippingCubit Tests', () {
    test('initial state has isOutside as false', () {
      final cubit = _buildCubit();
      expect(cubit.state.isOutside, isFalse);
      expect(cubit.state, isA<ShippingInitial>());
    });

    test('toggleShippingType sets isOutside to true', () {
      final cubit = _buildCubit();
      cubit.toggleShippingType(true);
      expect(cubit.state.isOutside, isTrue);
      expect(cubit.state, isA<ShippingInitial>());
    });

    test('toggleShippingType sets isOutside to false', () {
      final cubit = _buildCubit();
      cubit.toggleShippingType(true);
      cubit.toggleShippingType(false);
      expect(cubit.state.isOutside, isFalse);
    });
  });
}
