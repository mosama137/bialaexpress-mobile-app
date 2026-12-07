import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:tawseel/features/store/data/models/store_models.dart';
import 'package:tawseel/features/store/presentation/cubit/store_orders_cubit.dart';
import 'package:tawseel/features/store/presentation/cubit/store_products_cubit.dart';
import 'package:tawseel/features/store/presentation/views/store_offers_screen.dart';
import 'package:tawseel/features/store/presentation/views/store_orders_screen.dart';
import 'package:tawseel/features/store/presentation/views/store_products_screen.dart';
import 'package:tawseel/features/store/presentation/widgets/store_product_card.dart';

class _FakeStoreProductsCubit extends MockCubit<StoreProductsState>
    implements StoreProductsCubit {
  @override
  Future<void> load({bool silent = false}) async {}

  @override
  Future<String?> toggleStatus(int id, bool isActive) async => null;

  @override
  Future<String?> setOffer(
    int id, {
    required String offerPrice,
    DateTime? offerExpiresAt,
  }) async => null;

  @override
  Future<String?> deleteOffer(int id) async => null;

  @override
  Future<String?> deleteProduct(int id) async => null;
}

class _FakeStoreOrdersCubit extends MockCubit<StoreOrdersState>
    implements StoreOrdersCubit {
  @override
  Future<void> loadAll() async {}

  @override
  Future<void> loadActive({bool silent = false}) async {}

  @override
  Future<void> loadHistory({bool silent = false}) async {}

  @override
  Future<String?> markPrepared(int shopOrderId) async => null;
}

void main() {
  final sampleProducts = [
    StoreProductModel(
      id: 1,
      category: 'RESTAURANT',
      subcategoryId: 10,
      subcategoryName: 'ساندوتشات',
      name: 'شاورما عربي كبير',
      price: '100.00',
      offerPrice: '80.00',
      offerExpiresAt: DateTime.now().add(const Duration(hours: 20)),
      isActive: true,
    ),
    const StoreProductModel(
      id: 2,
      category: 'RESTAURANT',
      subcategoryId: 11,
      subcategoryName: 'مشروبات',
      name: 'عصير مانجو فريش',
      price: '40.00',
      isActive: true,
    ),
    const StoreProductModel(
      id: 3,
      category: 'RESTAURANT',
      name: 'وجبة عائلية',
      price: '250.00',
      isActive: false,
    ),
  ];

  final sampleSubcategories = const [
    StoreSubcategoryModel(id: 10, category: 'RESTAURANT', name: 'ساندوتشات'),
    StoreSubcategoryModel(id: 11, category: 'RESTAURANT', name: 'مشروبات'),
  ];

  final sampleActiveOrders = [
    StoreOrderModel(
      shopOrderId: 501,
      orderId: 9001,
      formattedOrderId: '#9001',
      shopSequence: 1,
      shopName: 'مطعم الشام',
      items: const [
        StoreOrderItem(
          itemName: 'شاورما عربي كبير',
          quantity: 2,
          unit: 'قطعة',
          price: '80.00',
        ),
      ],
      orderStatus: 'IN_PROGRESS',
      shopStatus: 'PENDING',
      captain: const StoreOrderCaptain(name: 'أحمد كابتن', phone: '01012345678'),
      createdAt: DateTime.now().subtract(const Duration(minutes: 6)),
    ),
  ];

  group('StoreProductModel computed getters', () {
    test('computes discountPercent, savingsAmount, and isOfferExpiringSoon', () {
      final product = sampleProducts.first;
      expect(product.hasActiveOffer, isTrue);
      expect(product.discountPercent, 20);
      expect(product.savingsAmount, 20.0);
      expect(product.isOfferExpiringSoon, isTrue);
    });

    test('returns null discount when no active offer', () {
      final product = sampleProducts[1];
      expect(product.hasActiveOffer, isFalse);
      expect(product.discountPercent, isNull);
      expect(product.savingsAmount, isNull);
      expect(product.isOfferExpiringSoon, isFalse);
    });
  });

  group('StoreProductsScreen UI', () {
    testWidgets('renders Grid cards by default and toggles cleanly to List view',
        (tester) async {
      final cubit = _FakeStoreProductsCubit();
      whenListen(
        cubit,
        const Stream<StoreProductsState>.empty(),
        initialState: StoreProductsState(
          products: sampleProducts,
          subcategories: sampleSubcategories,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: BlocProvider<StoreProductsCubit>.value(
              value: cubit,
              child: const StoreProductsScreen(),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.byType(StoreProductGridCard), findsNWidgets(3));
      expect(find.byType(StoreProductListCard), findsNothing);
      expect(find.text('خصم 20%'), findsOneWidget);
      expect(find.text('80 ج.م'), findsOneWidget);

      // Toggle to List view
      await tester.tap(find.byTooltip('عرض قائمة'));
      await tester.pumpAndSettle();

      expect(find.byType(StoreProductListCard), findsNWidgets(3));
      expect(find.byType(StoreProductGridCard), findsNothing);

      // Filter by active offers only
      await tester.tap(find.text('عروض نشطة (1)'));
      await tester.pumpAndSettle();

      expect(find.byType(StoreProductListCard), findsOneWidget);
      expect(find.text('شاورما عربي كبير'), findsOneWidget);
    });

    testWidgets('opens Offer Bottom Sheet and applies 20% quick discount preset',
        (tester) async {
      final cubit = _FakeStoreProductsCubit();
      whenListen(
        cubit,
        const Stream<StoreProductsState>.empty(),
        initialState: StoreProductsState(
          products: [sampleProducts[1]], // عصير مانجو فريش - 40 ج.م (no offer)
          subcategories: sampleSubcategories,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: BlocProvider<StoreProductsCubit>.value(
              value: cubit,
              child: const StoreProductsScreen(),
            ),
          ),
        ),
      );
      await tester.pump();

      await tester.tap(find.text('إضافة عرض'));
      await tester.pumpAndSettle();

      expect(find.text('إضافة عرض خاص'), findsOneWidget);
      expect(find.text('20%'), findsOneWidget);

      await tester.tap(find.text('20%'));
      await tester.pump();

      // 20% off 40 = 32 ج.م, savings 8 ج.م
      expect(find.text('32'), findsOneWidget);
      expect(find.textContaining('سيوفر العميل 8 ج.م'), findsOneWidget);
    });
  });

  group('StoreOffersScreen UI', () {
    testWidgets('displays offer stats KPIs and active offer card',
        (tester) async {
      final cubit = _FakeStoreProductsCubit();
      whenListen(
        cubit,
        const Stream<StoreProductsState>.empty(),
        initialState: StoreProductsState(
          products: sampleProducts,
          subcategories: sampleSubcategories,
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Directionality(
            textDirection: TextDirection.rtl,
            child: BlocProvider<StoreProductsCubit>.value(
              value: cubit,
              child: const StoreOffersScreen(),
            ),
          ),
        ),
      );
      await tester.pump();

      expect(find.text('عروض المتجر'), findsOneWidget);
      expect(find.text('20%'), findsOneWidget);
      expect(find.text('شاورما عربي كبير'), findsOneWidget);
      expect(find.text('توفير 20 ج.م'), findsOneWidget);
    });
  });

  group('StoreOrdersScreen UI', () {
    testWidgets(
        'displays compact tappable order card and opens details screen with items, captain call, and prepare CTA',
        (tester) async {
      final cubit = _FakeStoreOrdersCubit();
      whenListen(
        cubit,
        const Stream<StoreOrdersState>.empty(),
        initialState: StoreOrdersState(
          activeOrders: sampleActiveOrders,
          historyOrders: const [],
        ),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: Scaffold(
            body: Directionality(
              textDirection: TextDirection.rtl,
              child: BlocProvider<StoreOrdersCubit>.value(
                value: cubit,
                child: const StoreOrdersScreen(),
              ),
            ),
          ),
        ),
      );
      await tester.pump();

      // Compact card in list: shows order ID, captain name, item count, and no buttons
      expect(find.text('طلب #9001'), findsOneWidget);
      expect(find.text('الكابتن: أحمد كابتن'), findsOneWidget);
      expect(find.text('1 صنف'), findsOneWidget);
      expect(find.text('1 بانتظار التجهيز'), findsOneWidget);
      expect(find.text('عرض تفاصيل الطلب'), findsNothing);
      expect(find.text('تم تجهيز الطلب'), findsNothing);

      // Tapping the order card opens the StoreOrderDetailsScreen directly
      await tester.tap(find.text('طلب #9001'));
      await tester.pumpAndSettle();

      expect(find.text('الأصناف المطلوبة'), findsOneWidget);
      expect(find.text('شاورما عربي كبير'), findsOneWidget);
      expect(find.text('×2 قطعة'), findsOneWidget);
      expect(find.text('الكابتن: أحمد كابتن'), findsOneWidget);
      expect(find.text('01012345678'), findsOneWidget);
      expect(find.text('اتصال'), findsOneWidget);
      expect(find.text('تم تجهيز الطلب'), findsOneWidget);
    });
  });
}
