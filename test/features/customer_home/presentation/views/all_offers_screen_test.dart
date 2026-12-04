import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/tour/app_tour_help_button.dart';
import 'package:tawseel/core/tour/app_tour_tooltip.dart';
import 'package:tawseel/features/customer_home/presentation/views/all_offers_screen.dart';
import 'package:tawseel/features/customer_home/presentation/widgets/home_offer_card.dart';
import 'package:tawseel/features/customer_home/presentation/widgets/home_offers_section.dart';
import 'package:tawseel/features/customer_products/domain/entities/catalog_product.dart';
import 'package:tawseel/features/customer_products/domain/repositories/products_repository.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_cubit.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_state.dart';

class _FakeProductsRepository implements ProductsRepository {
  _FakeProductsRepository(this.offersResult);
  final Result<List<CatalogProduct>> offersResult;

  @override
  Future<Result<List<CatalogProduct>>> getOffers() async => offersResult;

  @override
  Future<Result<CatalogProductBatch>> getProducts(
    String category, {
    int? storeId,
    String? cacheId,
  }) async => const Success(CatalogProductBatch());
}

class _FakeShopCubit extends Cubit<ShopState> implements ShopCubit {
  _FakeShopCubit() : super(const ShopUpdated(cart: []));

  @override
  void addOrMergePlace(
    String name,
    List<ShopItem> items, {
    String? category,
  }) {
    final currentCart = List<ShopPlace>.from(state.cart);
    currentCart.add(ShopPlace(name: name, items: items, category: category));
    emit(ShopUpdated(cart: currentCart));
  }

  @override
  void updateItemQuantity(int placeIndex, int itemIndex, int direction) {}

  @override
  void removeItem(int placeIndex, int itemIndex) {}

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

const _sampleOffers = [
  CatalogProduct(
    id: 1,
    category: 'RESTAURANT',
    storeName: 'كشري زيزو',
    name: 'كشري كبير',
    imgUrl: '',
    price: '100',
    offerPrice: '80', // 20% discount
    isOfferActive: true,
  ),
  CatalogProduct(
    id: 2,
    category: 'SUPERMARKET',
    storeName: 'ماركت النور',
    name: 'زيت عباد شمس',
    imgUrl: '',
    price: '200',
    offerPrice: '150', // 25% discount
    isOfferActive: true,
  ),
  CatalogProduct(
    id: 3,
    category: 'SUPERMARKET',
    storeName: 'ماركت النور',
    name: 'أرز بسمتي',
    imgUrl: '',
    price: '100',
    offerPrice: '40', // 60% discount
    isOfferActive: true,
  ),
];

void main() {
  tearDown(() async {
    await getIt.reset();
  });

  testWidgets(
    'Show More button in HomeOffersSection opens AllOffersScreen with offers',
    (tester) async {
      getIt.registerSingleton<ProductsRepository>(
        _FakeProductsRepository(const Success(_sampleOffers)),
      );
      getIt.registerSingleton<ShopCubit>(_FakeShopCubit());

      final router = GoRouter(
        initialLocation: '/',
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => const Scaffold(body: HomeOffersSection()),
          ),
          GoRoute(
            path: '/customer/offers',
            builder: (_, state) => AllOffersScreen(
              initialOffers: state.extra as List<CatalogProduct>?,
            ),
          ),
        ],
      );

      await tester.pumpWidget(MaterialApp.router(routerConfig: router));
      await tester.pumpAndSettle();

      expect(find.text('عرض المزيد'), findsOneWidget);
      await tester.tap(find.byKey(const Key('home_offers_show_more_button')));
      await tester.pumpAndSettle();

      expect(find.byType(AllOffersScreen), findsOneWidget);
      expect(find.text('3 عرض متاح'), findsOneWidget);
    },
  );

  testWidgets(
    'AllOffersScreen sorts by lowest price, highest price, and highest discount',
    (tester) async {
      getIt.registerSingleton<ShopCubit>(_FakeShopCubit());

      await tester.pumpWidget(
        const MaterialApp(
          home: AllOffersScreen(initialOffers: _sampleOffers),
        ),
      );
      await tester.pumpAndSettle();

      List<String> renderedProductNames() => tester
          .widgetList<HomeOfferCard>(find.byType(HomeOfferCard))
          .map((c) => c.product.name)
          .toList();

      // Sort: Price low to high -> 40 (أرز), 80 (كشري), 150 (زيت)
      await tester.tap(find.byKey(const Key('offers_sort_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('الأقل سعراً'));
      await tester.pumpAndSettle();
      expect(renderedProductNames(), ['أرز بسمتي', 'كشري كبير', 'زيت عباد شمس']);

      // Sort: Price high to low -> 150, 80, 40
      await tester.tap(find.byKey(const Key('offers_sort_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('الأعلى سعراً'));
      await tester.pumpAndSettle();
      expect(renderedProductNames(), ['زيت عباد شمس', 'كشري كبير', 'أرز بسمتي']);

      // Sort: Highest discount -> 60% (أرز), 25% (زيت), 20% (كشري)
      await tester.tap(find.byKey(const Key('offers_sort_dropdown')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('أعلى خصم'));
      await tester.pumpAndSettle();
      expect(renderedProductNames(), ['أرز بسمتي', 'زيت عباد شمس', 'كشري كبير']);
    },
  );

  testWidgets(
    'AllOffersScreen filters by category chip and search query',
    (tester) async {
      getIt.registerSingleton<ShopCubit>(_FakeShopCubit());

      await tester.pumpWidget(
        const MaterialApp(
          home: AllOffersScreen(initialOffers: _sampleOffers),
        ),
      );
      await tester.pumpAndSettle();

      // Filter by 'مطاعم' -> only 1 offer
      await tester.tap(find.text('مطاعم'));
      await tester.pumpAndSettle();
      expect(find.text('1 عرض متاح'), findsOneWidget);
      expect(find.text('كشري كبير'), findsOneWidget);
      expect(find.text('أرز بسمتي'), findsNothing);

      // Reset to 'الكل' then search
      await tester.tap(find.text('الكل'));
      await tester.pumpAndSettle();
      expect(find.text('3 عرض متاح'), findsOneWidget);

      await tester.enterText(find.byType(TextField), 'زيت');
      await tester.pump(const Duration(milliseconds: 220));
      expect(find.text('1 عرض متاح'), findsOneWidget);
      expect(find.text('زيت عباد شمس'), findsOneWidget);
    },
  );

  testWidgets(
    'AllOffersScreen tour runs in visual order and auto-ignores categories when only one exists',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final tourService = AppTourService(await SharedPreferences.getInstance());
      getIt.registerSingleton<AppTourService>(tourService);
      getIt.registerSingleton<ShopCubit>(_FakeShopCubit());

      final singleCategoryOffers = _sampleOffers
          .where((p) => p.category == 'SUPERMARKET')
          .toList();

      await tester.pumpWidget(
        MaterialApp(
          home: AllOffersScreen(initialOffers: singleCategoryOffers),
        ),
      );
      for (var i = 0; i < 20; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.byType(AppTourHelpButton), findsOneWidget);
      expect(find.byType(AppTourTooltip), findsOneWidget);

      // Step 1/3: Search (categories step is auto-ignored since only 1 category exists)
      var tooltip = tester.widget<AppTourTooltip>(find.byType(AppTourTooltip));
      expect(tooltip.step.title, 'ابحث في العروض');
      expect(tooltip.stepCount, 3);

      await tester.tap(find.text('التالي'));
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      // Step 2/3: Sort dropdown
      tooltip = tester.widget<AppTourTooltip>(find.byType(AppTourTooltip));
      expect(tooltip.step.title, 'رتّب العروض بسهولة');

      await tester.tap(find.text('التالي'));
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      // Step 3/3: First offer card
      tooltip = tester.widget<AppTourTooltip>(find.byType(AppTourTooltip));
      expect(tooltip.step.title, 'أضف للسلة مباشرة');

      await tester.tap(find.text('إنهاء'));
      for (var i = 0; i < 25; i++) {
        await tester.pump(const Duration(milliseconds: 100));
      }

      expect(find.byType(AppTourTooltip), findsNothing);
      expect(tourService.isCompleted('all_offers_screen_tour'), isTrue);
      expect(tester.takeException(), isNull);
    },
  );
}
