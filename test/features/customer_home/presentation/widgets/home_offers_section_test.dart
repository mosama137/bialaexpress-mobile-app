import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/features/customer_home/presentation/widgets/home_offers_section.dart';
import 'package:tawseel/features/customer_products/domain/entities/catalog_product.dart';
import 'package:tawseel/features/customer_products/domain/repositories/products_repository.dart';

class _FakeProductsRepository implements ProductsRepository {
  final Result<List<CatalogProduct>> offersResult;

  _FakeProductsRepository(this.offersResult);

  @override
  Future<Result<List<CatalogProduct>>> getOffers() async => offersResult;

  @override
  Future<Result<CatalogProductBatch>> getProducts(
    String category, {
    int? storeId,
    String? cacheId,
  }) async =>
      const Success(CatalogProductBatch());
}

void main() {
  setUp(() {
    if (getIt.isRegistered<ProductsRepository>()) {
      getIt.unregister<ProductsRepository>();
    }
  });

  tearDown(() {
    if (getIt.isRegistered<ProductsRepository>()) {
      getIt.unregister<ProductsRepository>();
    }
  });

  testWidgets(
    'renders SizedBox.shrink when ProductsRepository is not registered',
    (tester) async {
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: HomeOffersSection(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('عروض عشانك'), findsNothing);
    },
  );

  testWidgets(
    'renders SizedBox.shrink when offers list is empty',
    (tester) async {
      getIt.registerSingleton<ProductsRepository>(
        _FakeProductsRepository(const Success([])),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: HomeOffersSection(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('عروض عشانك'), findsNothing);
    },
  );

  testWidgets(
    'renders SizedBox.shrink gracefully when repository returns Failure',
    (tester) async {
      getIt.registerSingleton<ProductsRepository>(
        _FakeProductsRepository(const Failure('Network error')),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: HomeOffersSection(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('عروض عشانك'), findsNothing);
    },
  );

  testWidgets(
    'renders offers section with discount badge, product name, store, and prices',
    (tester) async {
      const activeOffer = CatalogProduct(
        id: 7151,
        category: 'RESTAURANT',
        storeId: 52,
        storeName: 'كشري زيزو',
        name: 'عرض اليوم 4 كشري',
        imgUrl: '',
        price: '100.00',
        offerPrice: '50.00',
        isOfferActive: true,
      );

      getIt.registerSingleton<ProductsRepository>(
        _FakeProductsRepository(const Success([activeOffer])),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(
            body: HomeOffersSection(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('عروض عشانك'), findsOneWidget);
      expect(find.text('عروض حصرية'), findsOneWidget);
      expect(find.text('خصم 50%'), findsOneWidget);
      expect(find.text('عرض اليوم 4 كشري'), findsOneWidget);
      expect(find.text('كشري زيزو'), findsOneWidget);
      expect(find.text('50 ج.م'), findsOneWidget);
      expect(find.text('100 ج.م'), findsOneWidget);
    },
  );
}
