import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/theme/app_colors.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/core/widgets/checkout_layout.dart';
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
import 'package:tawseel/features/customer_stores/domain/entities/shop_store.dart';
import 'package:tawseel/features/customer_stores/domain/repositories/stores_repository.dart';
import 'package:tawseel/features/customer_stores/domain/usecases/get_stores_usecase.dart';
import 'package:tawseel/features/customer_stores/presentation/cubit/shop_stores_cubit.dart';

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

class _FakeStoresRepository implements StoresRepository {
  final Result<List<ShopStore>> result;
  _FakeStoresRepository(this.result);

  @override
  Future<Result<List<ShopStore>>> getStores() async => result;
}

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

ShopStoresCubit _buildStoresCubit({List<ShopStore> stores = const []}) =>
    ShopStoresCubit(GetStoresUseCase(_FakeStoresRepository(Success(stores))));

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

  testWidgets('category item controls stay usable at narrow widths', (
    tester,
  ) async {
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
    final storesCubit = _buildStoresCubit();
    addTearDown(storesCubit.close);
    for (final category in kShopCategories) {
      await tester.pumpWidget(
        MaterialApp(
          theme: AppTheme.lightTheme,
          home: MultiBlocProvider(
            providers: [
              BlocProvider.value(value: cubit),
              BlocProvider.value(value: storesCubit),
            ],
            child: ShopItemEntryScreen(
              key: ValueKey(category.title),
              category: category.title,
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final quantity = find.byKey(const Key('shop_quantity_field'));
      final units = find.byKey(const Key('shop_unit_field'));
      final add = find.text('إضافة للقائمة');
      expect(quantity, findsOneWidget);
      expect(units, findsOneWidget);
      expect(add, findsOneWidget);
      expect(
        tester.getCenter(find.byTooltip('زيادة كمية المنتج')).dx,
        greaterThan(tester.getCenter(find.byTooltip('تقليل كمية المنتج')).dx),
      );
      final quantityText = find.descendant(
        of: quantity,
        matching: find.byType(EditableText),
      );
      expect(
        (tester.getCenter(quantityText).dy - tester.getCenter(quantity).dy)
            .abs(),
        lessThanOrEqualTo(1),
      );
      for (final field in [find.byType(TextField)]) {
        for (var i = 0; i < field.evaluate().length; i++) {
          expect(tester.getSize(field.at(i)).height, inInclusiveRange(48, 72));
        }
      }
      expect(tester.getSize(units).width, lessThan(150));
      final originalWidth = tester.getSize(units).width;
      await tester.tap(units);
      await tester.pumpAndSettle();
      final options = kCategoryUnits[category.title] ?? kCategoryUnits['محلات اخرى']!;
      await tester.ensureVisible(find.text(options.last).last);
      await tester.tap(find.text(options.last).last);
      await tester.pumpAndSettle();
      expect(tester.getSize(units).width, originalWidth);
      expect(tester.takeException(), isNull);
    }
    await tester.pumpWidget(const SizedBox.shrink());
  });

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
          final expectedColumns = width == 320 ? 3 : 4;
          final cardSize = tester.getSize(cards.first);
          if (scale == 1) {
            normalHeight = cardSize.height;
          } else {
            expect(cardSize.height, greaterThan(normalHeight!));
          }
          for (var i = 0; i < kShopCategories.length; i++) {
            expect(tester.getSize(cards.at(i)), cardSize);
            final cardBounds = tester.getRect(cards.at(i));
            if (i % expectedColumns == 0) {
              if (i > 0) {
                expect(
                  cardBounds.top,
                  greaterThan(tester.getRect(cards.at(i - 1)).bottom),
                );
              }
            } else {
              final previousBounds = tester.getRect(cards.at(i - 1));
              expect(cardBounds.top, closeTo(previousBounds.top, 0.01));
              expect(cardBounds.right, lessThan(previousBounds.left));
            }
            final category = kShopCategories[i];
            final textBounds = tester.getRect(find.text(category.title));
            expect(textBounds.left, greaterThanOrEqualTo(cardBounds.left));
            expect(textBounds.right, lessThanOrEqualTo(cardBounds.right));
            expect(textBounds.bottom, lessThanOrEqualTo(cardBounds.bottom));
            expect(find.text(category.subtitle), findsNothing);
            final image = find.descendant(
              of: cards.at(i),
              matching: find.byType(Image),
            );
            expect(
              find.ancestor(of: image, matching: find.byType(ClipOval)),
              findsOneWidget,
            );
            final imageSize = tester.getSize(image);
            expect(imageSize.width / imageSize.height, closeTo(1, 0.01));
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
        final storesCubit = _buildStoresCubit();
        addTearDown(storesCubit.close);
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
          home: MultiBlocProvider(
            providers: [
              BlocProvider.value(value: cubit),
              BlocProvider.value(value: storesCubit),
            ],
            child: screen,
          ),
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
        final product = find.byType(TextField).first;
        await tester.ensureVisible(product);
        await tester.enterText(product, 'منتج إضافي باسم طويل للمراجعة');
        final units = find.byType(DropdownButtonFormField<String>);
        await tester.ensureVisible(units);
        await tester.tap(units);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('حزمة/ربطة').last);
        await tester.tap(find.text('حزمة/ربطة').last);
        await tester.pumpAndSettle();
        await tester.ensureVisible(find.text('إضافة للقائمة'));
        await tester.tap(find.text('إضافة للقائمة'));
        await tester.pumpAndSettle();
        for (final label in ['زيادة الكمية', 'تقليل الكمية', 'حذف المنتج']) {
          final controls = find.byWidgetPredicate(
            (widget) => widget is IconButton && widget.tooltip == label,
          );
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
        final plus = find.byWidgetPredicate(
          (widget) => widget is IconButton && widget.tooltip == 'زيادة الكمية',
        );
        final minus = find.byWidgetPredicate(
          (widget) => widget is IconButton && widget.tooltip == 'تقليل الكمية',
        );
        expect(
          tester.getCenter(plus.first).dx,
          greaterThan(tester.getCenter(minus.first).dx),
        );
        final footer = find.widgetWithText(ElevatedButton, 'متابعة إلى السلة');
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
      'addOrMergePlace keeps same-named stores of different categories apart',
      () {
        final cubit = _buildCubit();
        cubit.addOrMergePlace('الفهد', const [
          ShopItem(name: 'أرز', quantity: 1),
        ], category: 'سوبرماركت');
        cubit.addOrMergePlace('الفهد', const [
          ShopItem(name: 'كبدة', quantity: 1),
        ], category: 'مطعم');

        expect(cubit.state.cart, hasLength(2));
        expect(cubit.state.cart.first.category, 'سوبرماركت');
        expect(cubit.state.cart.last.category, 'مطعم');

        cubit.addOrMergePlace('الفهد', const [
          ShopItem(name: 'زيت', quantity: 1),
        ], category: 'سوبرماركت');

        expect(cubit.state.cart, hasLength(2));
        expect(cubit.state.cart.first.items, hasLength(2));
      },
    );

    test('cart edits preserve a place category and status', () {
      final cubit = _buildCubit();
      cubit.addOrMergePlace('الفهد', const [
        ShopItem(name: 'أرز', quantity: 2),
      ], category: 'سوبرماركت');
      cubit.updateItemQuantity(0, 0, 1);

      expect(cubit.state.cart.single.category, 'سوبرماركت');
      cubit.removeItem(0, 0);
      expect(cubit.state.cart, isEmpty);
    });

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

    test('updateItemQuantity preserves price, compareAtPrice and productId', () {
      final cubit = _buildCubit();
      cubit.addOrMergePlace('سوبرماركت', const [
        ShopItem(
          name: 'شوكولاتة',
          quantity: 1,
          unit: 'قطعة',
          price: '25.00',
          compareAtPrice: '30.00',
          productId: 123,
        ),
      ]);

      cubit.updateItemQuantity(0, 0, 1);
      final item = cubit.state.cart.first.items.first;
      expect(item.quantity, 2);
      expect(item.price, '25.00');
      expect(item.compareAtPrice, '30.00');
      expect(item.productId, 123);
      expect(item.subtotal, 50.0);
    });

    test('cart counts map places to their home category', () {
      final counts = shopCartItemCounts(const [
        ShopPlace(
          name: 'بنده',
          category: 'سوبرماركت',
          items: [
            ShopItem(name: 'أرز', quantity: 1),
            ShopItem(name: 'خبز', quantity: 1),
          ],
        ),
        ShopPlace(
          name: 'صيدلية النور',
          category: 'صيدلية',
          items: [ShopItem(name: 'بنادول', quantity: 1)],
        ),
        ShopPlace(
          name: 'خضروات',
          items: [ShopItem(name: 'جزر', quantity: 1)],
        ),
        ShopPlace(
          name: 'مكان مخصص',
          items: [ShopItem(name: 'شيء', quantity: 1)],
        ),
      ]);

      expect(counts, {'سوبرماركت': 2, 'صيدلية': 1, 'خضار وفاكهة': 1});
    });
  });

  group('ShopItemEntryScreen Widget Tests', () {
    late ShopCubit shopCubit;
    late ShopStoresCubit storesCubit;

    setUp(() {
      shopCubit = _buildCubit();
      storesCubit = _buildStoresCubit();
    });

    Widget createWidgetUnderTest(String category) {
      return MaterialApp(
        home: MultiBlocProvider(
          providers: [
            BlocProvider<ShopCubit>.value(value: shopCubit),
            BlocProvider<ShopStoresCubit>.value(value: storesCubit),
          ],
          child: ShopItemEntryScreen(category: category),
        ),
      );
    }

    testWidgets(
      'محلات اخرى category shows اسم المكان field, other categories do not',
      (tester) async {
        await tester.pumpWidget(createWidgetUnderTest('سوبرماركت'));
        await tester.pumpAndSettle();
        expect(find.text('اسم المكان'), findsNothing);

        await tester.pumpWidget(createWidgetUnderTest('محلات اخرى'));
        await tester.pumpAndSettle();
        expect(find.text('اسم المكان'), findsOneWidget);
      },
    );

    testWidgets(
      'متابعة إلى السلة button is disabled until at least one item is added',
      (tester) async {
        await tester.pumpWidget(createWidgetUnderTest('سوبرماركت'));
        await tester.pumpAndSettle();

        final addToCartBtn = find.widgetWithText(
          ElevatedButton,
          'متابعة إلى السلة',
        );
        expect(tester.widget<ElevatedButton>(addToCartBtn).enabled, isFalse);

        await tester.enterText(find.byType(TextField).first, 'أرز');
        await tester.tap(find.text('إضافة للقائمة'));
        await tester.pumpAndSettle();

        expect(tester.widget<ElevatedButton>(addToCartBtn).enabled, isTrue);
      },
    );

    testWidgets('quantity stepper follows whole and weight units', (
      tester,
    ) async {
      await tester.pumpWidget(createWidgetUnderTest('سوبرماركت'));
      await tester.pumpAndSettle();

      final quantity = find.byKey(const Key('shop_quantity_field'));
      String quantityText() =>
          tester.widget<TextField>(quantity).controller!.text;
      expect(quantityText(), '1');

      await tester.tap(find.byTooltip('زيادة كمية المنتج'));
      await tester.pump();
      expect(quantityText(), '2');

      await tester.tap(find.byKey(const Key('shop_unit_field')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('كيلو').last);
      await tester.pumpAndSettle();
      await tester.tap(find.byTooltip('تقليل كمية المنتج'));
      await tester.pump();
      expect(quantityText(), '1.5');
    });

    testWidgets('item validation stays inline and does not add a draft', (
      tester,
    ) async {
      await tester.pumpWidget(createWidgetUnderTest('سوبرماركت'));
      await tester.pumpAndSettle();

      await tester.tap(find.text('إضافة للقائمة'));
      await tester.pumpAndSettle();
      expect(find.text('الرجاء إدخال اسم المنتج'), findsOneWidget);
      expect(find.text('قائمة مشترياتي'), findsNothing);

      await tester.enterText(find.byType(TextField).first, 'أرز');
      await tester.enterText(find.byKey(const Key('shop_quantity_field')), '0');
      await tester.tap(find.text('إضافة للقائمة'));
      await tester.pumpAndSettle();
      expect(find.text('الرجاء إدخال كمية صحيحة أكبر من صفر'), findsOneWidget);
      expect(find.text('قائمة مشترياتي'), findsNothing);
    });
  });

  group('Shop store name picker', () {
    const supermarketStores = [
      ShopStore(id: 1, category: 'SUPERMARKET', name: 'بنده'),
      ShopStore(id: 2, category: 'SUPERMARKET', name: 'الفهد'),
    ];

    Widget pickerApp({
      required ShopCubit shop,
      required ShopStoresCubit stores,
      required ShopItemEntryScreen screen,
    }) {
      return MaterialApp(
        home: MultiBlocProvider(
          providers: [
            BlocProvider<ShopCubit>.value(value: shop),
            BlocProvider<ShopStoresCubit>.value(value: stores),
          ],
          child: screen,
        ),
      );
    }

    final productField = find.byWidgetPredicate(
      (w) => w is TextField && w.decoration?.hintText == 'أدخل اسم المنتج',
    );
    final addToCartButton = find.widgetWithText(
      ElevatedButton,
      'متابعة إلى السلة',
    );

    testWidgets(
      'picker lists store names and requires a selection before adding',
      (tester) async {
        final shop = _buildCubit();
        addTearDown(shop.close);
        final stores = _buildStoresCubit(stores: supermarketStores);
        addTearDown(stores.close);
        await tester.pumpWidget(
          pickerApp(
            shop: shop,
            stores: stores,
            screen: const ShopItemEntryScreen(category: 'سوبرماركت'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('اختر الماركت'), findsNWidgets(2));

        final storePicker = find.widgetWithText(
          DropdownButtonFormField<String>,
          'اختر الماركت',
        );
        final picker = tester.widget<DropdownButtonFormField<String>>(
          storePicker,
        );
        final decoration = picker.decoration;
        expect(
          (decoration.enabledBorder! as OutlineInputBorder).borderSide.color,
          AppColors.primaryMuted,
        );
        final prefix = decoration.prefixIcon! as Padding;
        expect(
          prefix.padding,
          const EdgeInsetsDirectional.only(
            start: 10,
            end: 6,
            top: 8,
            bottom: 8,
          ),
        );
        final chip = find.descendant(
          of: storePicker,
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.decoration is BoxDecoration &&
                (w.decoration! as BoxDecoration).color ==
                    AppColors.primaryFaintTint,
          ),
        );
        expect(tester.getSize(chip), const Size(32, 32));
        expect(
          tester.getRect(chip).center,
          isA<Offset>().having(
            (center) => tester.getRect(storePicker).contains(center),
            'inside the field',
            isTrue,
          ),
        );
        expect(
          find.descendant(
            of: storePicker,
            matching: find.byIcon(Icons.storefront_outlined),
          ),
          findsOneWidget,
        );
        final titles = tester.widgetList<Text>(find.text('اختر الماركت'));
        expect(
          titles.where((t) => t.style?.color == AppColors.black),
          hasLength(1),
        );
        expect(
          titles.where((t) => t.style?.color == AppColors.textSecondary),
          hasLength(1),
        );

        await tester.enterText(productField, 'أرز');
        await tester.tap(find.text('إضافة للقائمة'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(addToCartButton);
        await tester.tap(addToCartButton);
        await tester.pumpAndSettle();
        expect(
          find.text('الرجاء اختيار المتجر أولاً'),
          findsAtLeastNWidgets(1),
        );
        expect(shop.state.cart, isEmpty);

        // Let the snackbar's auto-dismiss timer finish.
        await tester.pump(const Duration(seconds: 5));
        await tester.pumpAndSettle();
      },
    );

    testWidgets(
      'store picker stays outlined and inside at narrow RTL large text',
      (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(320, 568);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        final shop = _buildCubit();
        addTearDown(shop.close);
        final stores = _buildStoresCubit(stores: supermarketStores);
        addTearDown(stores.close);
        await tester.pumpWidget(
          MaterialApp(
            theme: AppTheme.lightTheme,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                textScaler: const TextScaler.linear(2),
                boldText: true,
              ),
              child: child!,
            ),
            home: Directionality(
              textDirection: TextDirection.rtl,
              child: pickerApp(
                shop: shop,
                stores: stores,
                screen: const ShopItemEntryScreen(category: 'سوبرماركت'),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);

        final storePicker = find.widgetWithText(
          DropdownButtonFormField<String>,
          'اختر الماركت',
        );
        expect(storePicker, findsOneWidget);
        expect(tester.getSize(storePicker).height, inInclusiveRange(48, 96));
        final chip = find.descendant(
          of: storePicker,
          matching: find.byWidgetPredicate(
            (w) =>
                w is Container &&
                w.decoration is BoxDecoration &&
                (w.decoration! as BoxDecoration).color ==
                    AppColors.primaryFaintTint,
          ),
        );
        expect(tester.getSize(chip), const Size(32, 32));
        expect(
          tester.getRect(storePicker).contains(tester.getRect(chip).center),
          isTrue,
        );
        expect(
          (tester.getCenter(chip).dy - tester.getCenter(storePicker).dy).abs(),
          lessThanOrEqualTo(1),
        );
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets('picking a store adds the items under the store name', (
      tester,
    ) async {
      final shop = _buildCubit();
      addTearDown(shop.close);
      final stores = _buildStoresCubit(stores: supermarketStores);
      addTearDown(stores.close);
      await tester.pumpWidget(
        pickerApp(
          shop: shop,
          stores: stores,
          screen: const ShopItemEntryScreen(category: 'سوبرماركت'),
        ),
      );
      await tester.pumpAndSettle();
      await tester.tap(
        find.widgetWithText(DropdownButtonFormField<String>, 'اختر الماركت'),
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text('بنده').last);
      await tester.pumpAndSettle();

      await tester.enterText(productField, 'أرز');
      await tester.tap(find.text('إضافة للقائمة'));
      await tester.pumpAndSettle();
      await tester.ensureVisible(addToCartButton);
      await tester.tap(addToCartButton);
      await tester.pumpAndSettle();
      expect(find.text('تم إضافة المنتجات إلى السلة'), findsOneWidget);
      final goToCart = find.widgetWithText(ElevatedButton, 'اذهب للسلة');
      final goToCartStyle = tester.widget<ElevatedButton>(goToCart).style!;
      expect(goToCartStyle.backgroundColor!.resolve({}), AppColors.primaryDark);
      expect(goToCartStyle.foregroundColor!.resolve({}), AppColors.white);
      expect(shop.state.cart.single.name, 'بنده');
      expect(shop.state.cart.single.category, 'سوبرماركت');
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets(
      'preselects the existing store and switching keeps the old place',
      (tester) async {
        final shop = _buildCubit();
        addTearDown(shop.close);
        shop.addOrMergePlace('بنده', const [
          ShopItem(name: 'خبز', quantity: 1),
        ], category: 'سوبرماركت');
        final stores = _buildStoresCubit(stores: supermarketStores);
        addTearDown(stores.close);
        await tester.pumpWidget(
          pickerApp(
            shop: shop,
            stores: stores,
            screen: const ShopItemEntryScreen(
              category: 'سوبرماركت',
              existingItems: [ShopItem(name: 'خبز', quantity: 1)],
              existingPlaceName: 'بنده',
              existingPlaceCategory: 'سوبرماركت',
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('بنده'), findsOneWidget);
        expect(find.text('اختر الماركت'), findsOneWidget);
        expect(find.text('خبز'), findsOneWidget);

        await tester.tap(
          find.widgetWithText(DropdownButtonFormField<String>, 'بنده'),
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('الفهد').last);
        await tester.pumpAndSettle();

        await tester.enterText(productField, 'تمر');
        await tester.tap(find.text('إضافة للقائمة'));
        await tester.pumpAndSettle();
        expect(find.text('قائمة مشترياتي'), findsOneWidget);
        expect(find.text('في السلة'), findsOneWidget);
        expect(find.text('منتجات جديدة'), findsOneWidget);
        await tester.ensureVisible(addToCartButton);
        await tester.tap(addToCartButton);
        await tester.pumpAndSettle();
        expect(shop.state.cart, hasLength(2));
        expect(shop.state.cart.first.name, 'بنده');
        expect(shop.state.cart.first.items.single.name, 'خبز');
        expect(shop.state.cart.last.name, 'الفهد');
        expect(shop.state.cart.last.category, 'سوبرماركت');
        expect(shop.state.cart.last.items.single.name, 'تمر');
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'without store names the screen keeps the legacy category place',
      (tester) async {
        final shop = _buildCubit();
        addTearDown(shop.close);
        final stores = _buildStoresCubit();
        addTearDown(stores.close);
        await tester.pumpWidget(
          pickerApp(
            shop: shop,
            stores: stores,
            screen: const ShopItemEntryScreen(category: 'سوبرماركت'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('اختر الماركت'), findsNothing);

        await tester.enterText(productField, 'أرز');
        await tester.tap(find.text('إضافة للقائمة'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(addToCartButton);
        await tester.tap(addToCartButton);
        await tester.pumpAndSettle();
        expect(shop.state.cart.single.name, 'سوبرماركت');
        expect(shop.state.cart.single.category, isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'a failed store-name load hides the picker and keeps legacy behavior',
      (tester) async {
        final shop = _buildCubit();
        addTearDown(shop.close);
        final stores = ShopStoresCubit(
          GetStoresUseCase(_FakeStoresRepository(const Failure('offline'))),
        );
        addTearDown(stores.close);
        await tester.pumpWidget(
          pickerApp(
            shop: shop,
            stores: stores,
            screen: const ShopItemEntryScreen(category: 'سوبرماركت'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.text('اختر الماركت'), findsOneWidget);
        expect(find.text('تعذر تحميل أسماء المتاجر.'), findsOneWidget);
        expect(find.text('إعادة المحاولة'), findsOneWidget);

        await tester.enterText(productField, 'أرز');
        final contentScroll = find
            .descendant(
              of: find.byType(CheckoutLayout),
              matching: find.byType(Scrollable),
            )
            .first;
        await tester.scrollUntilVisible(
          find.text('إضافة للقائمة'),
          120,
          scrollable: contentScroll,
        );
        await tester.pumpAndSettle();
        await tester.tap(find.text('إضافة للقائمة'));
        await tester.pumpAndSettle();
        await tester.ensureVisible(addToCartButton);
        await tester.tap(addToCartButton);
        await tester.pumpAndSettle();
        expect(shop.state.cart.single.name, 'سوبرماركت');
        expect(shop.state.cart.single.category, isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      },
    );

    testWidgets(
      'محلات اخرى never shows the picker even when other categories have stores',
      (tester) async {
        final shop = _buildCubit();
        addTearDown(shop.close);
        final stores = _buildStoresCubit(stores: supermarketStores);
        addTearDown(stores.close);
        await tester.pumpWidget(
          pickerApp(
            shop: shop,
            stores: stores,
            screen: const ShopItemEntryScreen(category: 'محلات اخرى'),
          ),
        );
        await tester.pumpAndSettle();
        expect(find.byType(DropdownButtonFormField<String>), findsOneWidget);
        expect(find.text('اختر الماركت'), findsNothing);
        expect(find.text('اسم المكان'), findsOneWidget);
      },
    );

    Future<Object?> tapCategory(WidgetTester tester, String category) async {
      Object? extra;
      final shop = _buildCubit();
      addTearDown(shop.close);
      final stores = _buildStoresCubit(stores: supermarketStores);
      addTearDown(stores.close);
      await stores.load();
      shop.addOrMergePlace('بنده', const [
        ShopItem(name: 'خبز', quantity: 1),
      ], category: 'سوبرماركت');
      shop.addOrMergePlace('سوبرماركت', const [
        ShopItem(name: 'أرز', quantity: 1),
      ]);
      shop.addOrMergePlace('خضار وفاكهة', const [
        ShopItem(name: 'جزر', quantity: 1),
      ]);
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (context, state) => MultiBlocProvider(
              providers: [
                BlocProvider<ShopCubit>.value(value: shop),
                BlocProvider<ShopStoresCubit>.value(value: stores),
              ],
              child: const Scaffold(body: ShopCategoryGrid()),
            ),
          ),
          GoRoute(
            path: '/customer/shop/items',
            builder: (context, state) {
              extra = state.extra;
              return const Scaffold();
            },
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();
      await tester.tap(
        find.descendant(
          of: find.ancestor(
            of: find.text(category),
            matching: find.byType(MergeSemantics),
          ),
          matching: find.byType(InkWell),
        ),
      );
      await tester.pumpAndSettle();
      return extra;
    }

    testWidgets(
      'a category with store names always opens a fresh entry screen',
      (tester) async {
        final extra = await tapCategory(tester, 'سوبرماركت');
        expect(extra, 'سوبرماركت');
      },
    );

    testWidgets(
      'a category without store names still reopens its existing place',
      (tester) async {
        // The picker fixture only has SUPERMARKET stores, so vegetables fall
        // back to the legacy reopen path.
        final extra = await tapCategory(tester, 'خضار وفاكهة');
        expect(extra, isA<ShopItemEntryArgs>());
        final args = extra! as ShopItemEntryArgs;
        expect(args.category, 'خضار وفاكهة');
        expect(args.existingItems, isNotNull);
        expect(args.existingItems!.single.name, 'جزر');
      },
    );
  });
}
