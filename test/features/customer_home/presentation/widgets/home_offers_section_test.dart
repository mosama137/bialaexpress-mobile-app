import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/features/customer_home/presentation/widgets/home_offers_section.dart';
import 'package:tawseel/features/customer_products/domain/entities/catalog_product.dart';
import 'package:tawseel/features/customer_products/domain/repositories/products_repository.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_cubit.dart';
import 'package:tawseel/features/customer_shop/presentation/cubit/shop_state.dart';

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

class _FakeShopCubit extends Cubit<ShopState> implements ShopCubit {
  _FakeShopCubit([List<ShopPlace> initialCart = const []])
      : super(ShopUpdated(cart: initialCart));

  @override
  void addOrMergePlace(
    String name,
    List<ShopItem> items, {
    String? status,
    String? category,
  }) {
    final currentCart = List<ShopPlace>.from(state.cart);
    final placeIndex = currentCart.indexWhere(
      (p) => p.name == name && (category == null || p.category == category),
    );
    if (placeIndex >= 0) {
      final existingPlace = currentCart[placeIndex];
      final updatedItems = List<ShopItem>.from(existingPlace.items);
      for (final newItem in items) {
        final existingItemIndex = updatedItems.indexWhere(
          (i) =>
              (newItem.productId != null && i.productId == newItem.productId) ||
              i.name == newItem.name,
        );
        if (existingItemIndex >= 0) {
          final existing = updatedItems[existingItemIndex];
          updatedItems[existingItemIndex] = ShopItem(
            name: existing.name,
            quantity: existing.quantity + newItem.quantity,
            unit: existing.unit,
            imgUrl: existing.imgUrl,
            price: existing.price,
            compareAtPrice: existing.compareAtPrice,
            productId: existing.productId,
          );
        } else {
          updatedItems.add(newItem);
        }
      }
      currentCart[placeIndex] = ShopPlace(
        name: existingPlace.name,
        items: updatedItems,
        status: status ?? existingPlace.status,
        category: category ?? existingPlace.category,
      );
    } else {
      currentCart.add(
        ShopPlace(
          name: name,
          items: items,
          status: status,
          category: category,
        ),
      );
    }
    emit(ShopUpdated(cart: currentCart));
  }

  @override
  void updateItemQuantity(int placeIndex, int itemIndex, int direction) {
    if (placeIndex < 0 || placeIndex >= state.cart.length) return;
    final currentCart = List<ShopPlace>.from(state.cart);
    final place = currentCart[placeIndex];
    if (itemIndex < 0 || itemIndex >= place.items.length) return;
    final item = place.items[itemIndex];
    final step = kWholeUnitOnlyUnits.contains(item.unit) ? 1.0 : 0.5;
    final newQuantity = item.quantity + (direction * step);
    if (newQuantity <= 0) return;
    final updatedItems = List<ShopItem>.from(place.items);
    updatedItems[itemIndex] = ShopItem(
      name: item.name,
      quantity: newQuantity,
      unit: item.unit,
      imgUrl: item.imgUrl,
      price: item.price,
      compareAtPrice: item.compareAtPrice,
      productId: item.productId,
    );
    currentCart[placeIndex] = ShopPlace(
      name: place.name,
      items: updatedItems,
      status: place.status,
      category: place.category,
    );
    emit(ShopUpdated(cart: currentCart));
  }

  @override
  void removeItem(int placeIndex, int itemIndex) {
    if (placeIndex < 0 || placeIndex >= state.cart.length) return;
    final currentCart = List<ShopPlace>.from(state.cart);
    final place = currentCart[placeIndex];
    if (itemIndex < 0 || itemIndex >= place.items.length) return;
    final updatedItems = List<ShopItem>.from(place.items)..removeAt(itemIndex);
    if (updatedItems.isEmpty) {
      currentCart.removeAt(placeIndex);
    } else {
      currentCart[placeIndex] = ShopPlace(
        name: place.name,
        items: updatedItems,
        status: place.status,
        category: place.category,
      );
    }
    emit(ShopUpdated(cart: currentCart));
  }

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

void main() {
  setUp(() {
    if (getIt.isRegistered<ProductsRepository>()) {
      getIt.unregister<ProductsRepository>();
    }
    if (getIt.isRegistered<ShopCubit>()) {
      getIt.unregister<ShopCubit>();
    }
  });

  tearDown(() {
    if (getIt.isRegistered<ProductsRepository>()) {
      getIt.unregister<ProductsRepository>();
    }
    if (getIt.isRegistered<ShopCubit>()) {
      getIt.unregister<ShopCubit>();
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

  testWidgets(
    'tapping cart icon adds item to cart and displays [- 1 +], decrementing to 0 reverts to cart icon',
    (tester) async {
      final shopCubit = _FakeShopCubit();
      getIt.registerSingleton<ShopCubit>(shopCubit);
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

      // Initially cart icon is present and counter is not shown
      expect(find.byIcon(Icons.add_shopping_cart_rounded), findsOneWidget);
      expect(find.text('1'), findsNothing);

      // Tap the cart icon to add to cart
      await tester.tap(find.byIcon(Icons.add_shopping_cart_rounded));
      await tester.pumpAndSettle();

      // Now counter [- 1 +] is visible and cart icon is hidden
      expect(find.byIcon(Icons.add_shopping_cart_rounded), findsNothing);
      expect(find.text('1'), findsOneWidget);
      expect(find.byIcon(Icons.add), findsOneWidget);
      expect(find.byIcon(Icons.remove), findsOneWidget);

      // Tap + to increment
      await tester.tap(find.byIcon(Icons.add));
      await tester.pumpAndSettle();
      expect(find.text('2'), findsOneWidget);

      // Tap - to decrement
      await tester.tap(find.byIcon(Icons.remove));
      await tester.pumpAndSettle();
      expect(find.text('1'), findsOneWidget);

      // Tap - again to decrement to 0 -> reverts to cart icon
      await tester.tap(find.byIcon(Icons.remove));
      await tester.pumpAndSettle();
      expect(find.byIcon(Icons.add_shopping_cart_rounded), findsOneWidget);
      expect(find.text('1'), findsNothing);
    },
  );

  testWidgets(
    'shows skeleton loading while waiting for slow network then reveals offers or collapses',
    (tester) async {
      final completer = Completer<Result<List<CatalogProduct>>>();
      getIt.registerSingleton<ProductsRepository>(
        _PendingProductsRepository(completer.future),
      );

      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: HomeOffersSection()),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('home_offers_skeleton')), findsOneWidget);

      completer.complete(const Success([]));
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('home_offers_skeleton')), findsNothing);
      expect(find.text('عروض عشانك'), findsNothing);
    },
  );

  testWidgets(
    'hydrates cached offers immediately while refreshing in background',
    (tester) async {
      SharedPreferences.setMockInitialValues({});
      final storage = StorageService(await SharedPreferences.getInstance());
      getIt.registerSingleton<StorageService>(storage);
      addTearDown(() => getIt.unregister<StorageService>());

      const cachedOffer = CatalogProduct(
        id: 7001,
        category: 'SUPERMARKET',
        storeId: 10,
        storeName: 'ماركت النور',
        name: 'زيت عرض خاص',
        imgUrl: '',
        price: '120',
        offerPrice: '90',
        isOfferActive: true,
      );

      // First load populates local cache.
      getIt.registerSingleton<ProductsRepository>(
        _FakeProductsRepository(const Success([cachedOffer])),
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: HomeOffersSection()),
        ),
      );
      await tester.pumpAndSettle();
      expect(find.text('زيت عرض خاص'), findsOneWidget);

      // Next visit with slow/pending network displays cached offer immediately
      // without showing skeleton.
      getIt.unregister<ProductsRepository>();
      final pending = Completer<Result<List<CatalogProduct>>>();
      getIt.registerSingleton<ProductsRepository>(
        _PendingProductsRepository(pending.future),
      );
      await tester.pumpWidget(
        const MaterialApp(
          home: Scaffold(body: HomeOffersSection(key: ValueKey('second'))),
        ),
      );
      await tester.pump();

      expect(find.byKey(const Key('home_offers_skeleton')), findsNothing);
      expect(find.text('زيت عرض خاص'), findsOneWidget);
      pending.complete(const Success([cachedOffer]));
      await tester.pumpAndSettle();
    },
  );
}

class _PendingProductsRepository implements ProductsRepository {
  _PendingProductsRepository(this.future);
  final Future<Result<List<CatalogProduct>>> future;

  @override
  Future<Result<List<CatalogProduct>>> getOffers() => future;

  @override
  Future<Result<CatalogProductBatch>> getProducts(
    String category, {
    int? storeId,
    String? cacheId,
  }) async =>
      const Success(CatalogProductBatch());
}
