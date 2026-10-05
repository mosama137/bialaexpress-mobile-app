import 'package:flutter_test/flutter_test.dart';
import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';
import 'package:tawseel/features/customer_history/domain/repositories/order_repository.dart';
import 'package:tawseel/features/customer_history/domain/usecases/create_order_usecase.dart';
import 'package:tawseel/features/customer_order_details/domain/entities/shop_status_entry.dart';
import 'package:tawseel/features/customer_shipping/presentation/cubit/shipping_cubit.dart';
import 'package:tawseel/features/customer_shipping/presentation/cubit/shipping_state.dart';
import 'package:tawseel/features/customer_shipping/presentation/views/shipping_type_selection_screen.dart';

/// Never actually called by the kept tests below — they only exercise the
/// type-toggle logic, which doesn't hit CreateOrderUseCase.
class FakeOrderRepository implements OrderRepository {
  @override
  Future<Result<int>> createOrder(Map<String, dynamic> body) =>
      throw UnimplementedError();

  @override
  Future<Result<List<RemoteOrderSummary>>> listOrders({
    int page = 1,
    int limit = 20,
  }) => throw UnimplementedError();

  @override
  Future<Result<void>> cancelOrder(int orderId) => throw UnimplementedError();

  @override
  Future<Result<int>> checkPromoCode(String promoCode) =>
      throw UnimplementedError();

  @override
  Future<Result<List<ShopStatusEntry>>> getShopStatus(int shoppingOrderId) =>
      throw UnimplementedError();
}

late SharedPreferences _prefs;

ShippingCubit _buildCubit() => ShippingCubit(
  OrdersHistoryStore(_prefs),
  CreateOrderUseCase(FakeOrderRepository()),
);

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
    final tours = AppTourService(_prefs);
    await tours.markCompleted('shipping_type_screen_tour');
    getIt.registerSingleton<AppTourService>(tours);
  });
  tearDownAll(() => getIt.reset());

  testWidgets(
    'shipping choices remain readable and reachable on small RTL viewport at scale 2',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(
              context,
            ).copyWith(textScaler: const TextScaler.linear(2)),
            child: Directionality(
              textDirection: TextDirection.rtl,
              child: child!,
            ),
          ),
          home: const ShippingTypeSelectionScreen(),
        ),
      );
      await tester.pumpAndSettle();
      for (final size in [
        const Size(320, 568),
        const Size(844, 390),
        const Size(1024, 768),
      ]) {
        tester.view.physicalSize = size;
        await tester.pumpAndSettle();
        for (final title in ['شحن داخل مدينة بيلا', 'شحن خارج مدينة بيلا']) {
          await tester.ensureVisible(find.text(title));
          await tester.pumpAndSettle();
          expect(find.text(title).hitTestable(), findsOneWidget);
          expect(tester.takeException(), isNull);
        }
      }
    },
  );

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
