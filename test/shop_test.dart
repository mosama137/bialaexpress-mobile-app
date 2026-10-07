import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/features/customer_history/data/orders_history_store.dart';
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';
import 'package:tawseel/features/customer_history/domain/repositories/order_repository.dart';
import 'package:tawseel/features/customer_history/domain/usecases/create_order_usecase.dart';
import 'package:tawseel/features/customer_order_details/domain/entities/shop_status_entry.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_cubit.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_state.dart';
import 'package:tawseel/features/customer_shop/presentation/views/shop_item_entry_screen.dart';
import 'package:tawseel/features/customer_shop/presentation/views/shop_category_screen.dart';
import 'package:tawseel/features/customer_shop/presentation/shop_categories.dart';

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
    String? status,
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
    await tours.markCompleted('shop_category_screen_tour');
    getIt.registerSingleton<AppTourService>(tours);
  });
  tearDownAll(() => getIt.reset());

  testWidgets(
    'category inputs fit their text without full-width quantity rows',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 667);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      await tester.runAsync(() async {
        final font = FontLoader('Cairo')
          ..addFont(rootBundle.load('assets/fonts/Cairo-Variable.ttf'));
        await font.load();
      });
      final cubit = _buildCubit();
      addTearDown(cubit.close);
      for (final category in kShopCategories) {
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            home: BlocProvider.value(
              value: cubit,
              child: ShopItemEntryScreen(
                key: ValueKey(category.title),
                category: category.title,
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        final quantity = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.hintText == 'الكمية',
        );
        final units = find.byType(DropdownButtonFormField<String>);
        final add = find.widgetWithIcon(ElevatedButton, Icons.add);
        for (final field in [find.byType(TextField), units]) {
          for (var i = 0; i < field.evaluate().length; i++) {
            expect(
              tester.getSize(field.at(i)).height,
              inInclusiveRange(48, 60),
            );
          }
        }
        expect(tester.getSize(quantity).width, lessThan(100));
        expect(tester.getSize(units).width, lessThan(150));
        expect(
          tester.getCenter(quantity).dy,
          closeTo(tester.getCenter(units).dy, 1),
        );
        expect(
          tester.getCenter(quantity).dy,
          closeTo(tester.getCenter(add).dy, 1),
        );
        final originalWidth = tester.getSize(units).width;
        await tester.tap(units);
        await tester.pumpAndSettle();
        final options =
            kCategoryUnits[category.title] ?? kCategoryUnits['اخرى']!;
        await tester.ensureVisible(find.text(options.last).last);
        await tester.tap(find.text(options.last).last);
        await tester.pumpAndSettle();
        expect(tester.getSize(units).width, originalWidth);
        expect(tester.takeException(), isNull);
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  testWidgets(
    'all category cards share dimensions across widths and text scales',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      for (final width in [320.0, 390.0, 844.0, 1024.0]) {
        tester.view.physicalSize = Size(width, 768);
        double? normalHeight;
        for (final scale in [1.0, 2.0]) {
          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: TextScaler.linear(scale),
                  boldText: scale > 1,
                ),
                child: child!,
              ),
              home: const Scaffold(
                body: SingleChildScrollView(
                  padding: EdgeInsets.all(16),
                  child: ShopCategoryGrid(),
                ),
              ),
            ),
          );
          await tester.pumpAndSettle();
          final cards = find.byType(MergeSemantics);
          expect(cards, findsNWidgets(kShopCategories.length));
          final cardSize = tester.getSize(cards.first);
          if (scale == 1) {
            normalHeight = cardSize.height;
          } else {
            expect(cardSize.height, greaterThan(normalHeight!));
          }
          for (var i = 0; i < kShopCategories.length; i++) {
            expect(tester.getSize(cards.at(i)), cardSize);
            final cardBounds = tester.getRect(cards.at(i));
            final category = kShopCategories[i];
            for (final text in [category.title, category.subtitle]) {
              final textBounds = tester.getRect(find.text(text));
              expect(textBounds.left, greaterThanOrEqualTo(cardBounds.left));
              expect(textBounds.right, lessThanOrEqualTo(cardBounds.right));
              expect(textBounds.bottom, lessThanOrEqualTo(cardBounds.bottom));
            }
            final image = find.descendant(
              of: cards.at(i),
              matching: find.byType(Image),
            );
            final imageSize = tester.getSize(image);
            expect(imageSize.width / imageSize.height, closeTo(1.5, 0.01));
          }
          expect(tester.takeException(), isNull);
        }
      }
      await tester.pumpWidget(const SizedBox.shrink());
    },
  );

  for (final size in [
    const Size(320, 568),
    const Size(844, 390),
    const Size(1024, 768),
  ]) {
    testWidgets(
      'shop categories and long item controls at $size, RTL scale 2',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = size;
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final cubit = _buildCubit();
        addTearDown(cubit.close);
        Widget host(Widget screen) => MaterialApp(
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
          home: BlocProvider.value(value: cubit, child: screen),
        );
        await tester.pumpWidget(
          host(
            const Scaffold(
              body: SingleChildScrollView(child: ShopCategoryGrid()),
            ),
          ),
        );
        await tester.pumpAndSettle();
        for (final category in kShopCategories) {
          await tester.ensureVisible(find.text(category.title));
          await tester.pumpAndSettle();
          final card = find.ancestor(
            of: find.text(category.title),
            matching: find.byType(MergeSemantics),
          );
          final ink = find.descendant(of: card, matching: find.byType(InkWell));
          final bounds = tester.getRect(ink);
          final titleCenter = tester.getCenter(find.text(category.title));
          // Tall cards can extend above a landscape viewport after scrolling
          // their title into view. Check the tap surface at that visible title.
          expect(
            ink.hitTestable(
              at: Alignment(
                2 * (titleCenter.dx - bounds.left) / bounds.width - 1,
                2 * (titleCenter.dy - bounds.top) / bounds.height - 1,
              ),
            ),
            findsOneWidget,
          );
          expect(tester.takeException(), isNull);
        }
        const existing = ShopItem(
          name: 'خضروات طازجة من المتجر باسم طويل للغاية',
          quantity: 999,
          unit: 'حزمة/ربطة',
        );
        cubit.addOrMergePlace('خضروات', const [existing]);
        await tester.pumpWidget(
          host(
            const ShopItemEntryScreen(
              category: 'خضروات',
              existingItems: [existing],
            ),
          ),
        );
        await tester.pumpAndSettle();
        final product = find.byWidgetPredicate(
          (w) => w is TextField && w.decoration?.hintText == 'أدخل اسم المنتج',
        );
        await tester.ensureVisible(product);
        await tester.enterText(product, 'منتج إضافي باسم طويل للمراجعة');
        final units = find.byType(DropdownButtonFormField<String>);
        await tester.ensureVisible(units);
        await tester.tap(units);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('حزمة/ربطة').last);
        await tester.tap(find.text('حزمة/ربطة').last);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.byIcon(Icons.add));
        await tester.tap(find.byIcon(Icons.add));
        await tester.pumpAndSettle();
        for (final label in ['زيادة الكمية', 'تقليل الكمية', 'حذف المنتج']) {
          final controls = find.widgetWithIcon(IconButton, switch (label) {
            'زيادة الكمية' => Icons.add_rounded,
            'تقليل الكمية' => Icons.remove_rounded,
            _ => Icons.close_rounded,
          });
          expect(controls, findsNWidgets(2));
          for (var i = 0; i < 2; i++) {
            await tester.ensureVisible(controls.at(i));
            await tester.pumpAndSettle();
            expect(controls.at(i).hitTestable(), findsOneWidget);
            expect(
              tester.getSize(controls.at(i)).width,
              greaterThanOrEqualTo(48),
            );
            expect(
              tester.getSize(controls.at(i)).height,
              greaterThanOrEqualTo(48),
            );
          }
        }
        final footer = find.widgetWithText(ElevatedButton, 'أضف للسلة');
        await tester.ensureVisible(footer);
        await tester.pumpAndSettle();
        expect(footer.hitTestable(), findsOneWidget);
        expect(tester.widget<ElevatedButton>(footer).enabled, isTrue);
        expect(tester.takeException(), isNull);
        final controller = tester.widget<TextField>(product).controller;
        addTearDown(tester.view.resetViewInsets);
        tester.view.physicalSize = const Size(844, 390);
        tester.view.viewInsets = const FakeViewPadding(bottom: 140);
        await tester.pumpAndSettle();
        await tester.ensureVisible(footer);
        await tester.pumpAndSettle();
        expect(footer.hitTestable(), findsOneWidget);
        expect(tester.widget<TextField>(product).controller, same(controller));
        expect(find.text('منتج إضافي باسم طويل للمراجعة'), findsOneWidget);
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );
  }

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
