import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';
import 'package:tawseel/features/customer_history/domain/repositories/order_repository.dart';
import 'package:tawseel/features/customer_history/domain/usecases/create_order_usecase.dart';
import 'package:tawseel/features/customer_order_details/domain/entities/shop_status_entry.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_cubit.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_state.dart';
import 'package:tawseel/features/customer_shop/presentation/views/shop_item_entry_screen.dart';

/// Never actually called by the kept tests below — they only exercise cart
/// manipulation, which doesn't hit CreateOrderUseCase.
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

class MockStorageService extends Mock implements StorageService {}

late SharedPreferences _prefs;

ShopCubit _buildCubit() {
  final storageService = MockStorageService();
  when(() => storageService.getCartJson()).thenReturn(null);
  when(() => storageService.clearCart()).thenAnswer((_) async {});
  when(() => storageService.saveCartJson(any())).thenAnswer((_) async {});
  return ShopCubit(
    OrdersHistoryStore(_prefs),
    CreateOrderUseCase(FakeOrderRepository()),
    storageService,
  );
}

void main() {
  setUpAll(() async {
    SharedPreferences.setMockInitialValues({});
    _prefs = await SharedPreferences.getInstance();
    final tours = AppTourService(_prefs);
    await tours.markCompleted('shop_item_entry_screen_tour');
    getIt.registerSingleton<AppTourService>(tours);
  });
  tearDownAll(() => getIt.reset());

  group('ShopCubit Tests', () {
    test('initial state has empty cart', () {
      final cubit = _buildCubit();
      expect(cubit.state.cart, isEmpty);
      expect(cubit.state, isA<ShopInitial>());
    });

    test('addOrMergePlace adds a new place', () {
      final cubit = _buildCubit();
      cubit.addOrMergePlace('سوبرماركت', const [
        ShopItem(name: 'أرز', quantity: 2),
      ]);

      expect(cubit.state.cart, hasLength(1));
      expect(cubit.state.cart.first.name, 'سوبرماركت');
      expect(cubit.state.cart.first.items, [
        const ShopItem(name: 'أرز', quantity: 2),
      ]);
    });

    test(
      'addOrMergePlace merges into an existing place with the same name',
      () {
        final cubit = _buildCubit();
        cubit.addOrMergePlace('سوبرماركت', const [
          ShopItem(name: 'أرز', quantity: 2),
        ]);
        cubit.addOrMergePlace('سوبرماركت', const [
          ShopItem(name: 'زيت', quantity: 1),
        ]);

        expect(cubit.state.cart, hasLength(1));
        expect(cubit.state.cart.first.items, hasLength(2));
      },
    );

    test(
      'removeItem removes just that item, keeps the place if others remain',
      () {
        final cubit = _buildCubit();
        cubit.addOrMergePlace('سوبرماركت', const [
          ShopItem(name: 'أرز', quantity: 2),
          ShopItem(name: 'زيت', quantity: 1),
        ]);
        cubit.removeItem(0, 0);

        expect(cubit.state.cart, hasLength(1));
        expect(cubit.state.cart.first.items, [
          const ShopItem(name: 'زيت', quantity: 1),
        ]);
      },
    );

    test(
      'removeItem removes the whole place when its last item is removed',
      () {
        final cubit = _buildCubit();
        cubit.addOrMergePlace('صيدلية', const [
          ShopItem(name: 'دواء', quantity: 1),
        ]);
        cubit.removeItem(0, 0);

        expect(cubit.state.cart, isEmpty);
      },
    );

    test('removePlace removes the whole place', () {
      final cubit = _buildCubit();
      cubit.addOrMergePlace('سوبرماركت', const [
        ShopItem(name: 'أرز', quantity: 2),
      ]);
      cubit.addOrMergePlace('صيدلية', const [
        ShopItem(name: 'دواء', quantity: 1),
      ]);
      cubit.removePlace(0);

      expect(cubit.state.cart, hasLength(1));
      expect(cubit.state.cart.first.name, 'صيدلية');
    });

    test(
      'updateItemQuantity steps by 1 for whole-unit items, never below the step',
      () {
        final cubit = _buildCubit();
        cubit.addOrMergePlace('سوبرماركت', const [
          ShopItem(name: 'أرز', quantity: 2, unit: 'قطعة'),
        ]);

        cubit.updateItemQuantity(0, 0, 1);
        expect(cubit.state.cart.first.items.first.quantity, 3);

        cubit.updateItemQuantity(0, 0, -1);
        cubit.updateItemQuantity(0, 0, -1);
        cubit.updateItemQuantity(0, 0, -1); // would go to 0 -> ignored
        expect(cubit.state.cart.first.items.first.quantity, 1);
      },
    );

    test('updateItemQuantity steps by 0.5 for weight/volume units', () {
      final cubit = _buildCubit();
      cubit.addOrMergePlace('سوبرماركت', const [
        ShopItem(name: 'لحمة', quantity: 1, unit: 'كيلو'),
      ]);

      cubit.updateItemQuantity(0, 0, 1);
      expect(cubit.state.cart.first.items.first.quantity, 1.5);

      cubit.updateItemQuantity(0, 0, -1);
      cubit.updateItemQuantity(0, 0, -1);
      expect(cubit.state.cart.first.items.first.quantity, 0.5);
    });
  });

  group('ShopItemEntryScreen Widget Tests', () {
    late ShopCubit shopCubit;

    setUp(() {
      shopCubit = _buildCubit();
    });

    Widget createWidgetUnderTest(String category) {
      return MaterialApp(
        home: BlocProvider<ShopCubit>.value(
          value: shopCubit,
          child: ShopItemEntryScreen(category: category),
        ),
      );
    }

    testWidgets(
      'اخرى category shows اسم المكان field, other categories do not',
      (tester) async {
        await tester.pumpWidget(createWidgetUnderTest('سوبرماركت'));
        await tester.pumpAndSettle();
        expect(find.text('اسم المكان'), findsNothing);

        await tester.pumpWidget(createWidgetUnderTest('اخرى'));
        await tester.pumpAndSettle();
        expect(find.text('اسم المكان'), findsOneWidget);
      },
    );

    testWidgets(
      'أضف للسلة button is disabled until at least one item is added',
      (tester) async {
        await tester.pumpWidget(createWidgetUnderTest('سوبرماركت'));
        await tester.pumpAndSettle();

        final addToCartBtn = find.widgetWithText(ElevatedButton, 'أضف للسلة');
        expect(tester.widget<ElevatedButton>(addToCartBtn).enabled, isFalse);

        await tester.enterText(find.byType(TextField).first, 'أرز');
        await tester.tap(find.byIcon(Icons.add));
        await tester.pumpAndSettle();

        expect(tester.widget<ElevatedButton>(addToCartBtn).enabled, isTrue);
      },
    );
  });
}
