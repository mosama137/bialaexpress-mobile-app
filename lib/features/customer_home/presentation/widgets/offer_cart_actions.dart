import 'package:flutter/material.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../customer_products/domain/entities/catalog_product.dart';
import '../../../customer_shop/presentation/cubit/shop_cubit.dart';
import '../../../customer_shop/presentation/cubit/shop_state.dart';
import '../../../customer_shop/presentation/shop_categories.dart';
import '../../../customer_stores/presentation/cubit/shop_stores_cubit.dart';

/// Shared offer pricing, store-status, and cart-mutation helpers reused by
/// both [HomeOffersSection] and [AllOffersScreen].
class OfferCartActions {
  OfferCartActions._();

  static String categoryTitleFor(CatalogProduct product) =>
      shopCategoryMetaFor(product.category)?.title ?? product.category;

  static String storeNameFor(CatalogProduct product) {
    final trimmed = product.storeName?.trim();
    if (trimmed != null && trimmed.isNotEmpty) return trimmed;
    return categoryTitleFor(product);
  }

  static double? numericEffectivePrice(CatalogProduct product) =>
      double.tryParse(product.offerPrice ?? product.price ?? '');

  static int? discountPercent(CatalogProduct product) {
    final origPrice = double.tryParse(
      product.compareAtPrice ?? product.price ?? '',
    );
    final offerPrice = double.tryParse(product.offerPrice ?? '');
    if (origPrice == null || offerPrice == null || origPrice <= offerPrice) {
      return null;
    }
    return ((origPrice - offerPrice) / origPrice * 100).round();
  }

  static bool isStoreOpen(CatalogProduct product) {
    final trimmed = product.storeName?.trim();
    if (trimmed == null || trimmed.isEmpty) return true;
    if (!getIt.isRegistered<ShopStoresCubit>()) return true;
    return getIt<ShopStoresCubit>().state.isOpenFor(product.category, trimmed);
  }

  static double quantityInCart(List<ShopPlace> cart, CatalogProduct product) {
    final categoryTitle = categoryTitleFor(product);
    final storeName = storeNameFor(product);

    final placeIndex = cart.indexWhere(
      (p) => p.name == storeName && p.category == categoryTitle,
    );
    if (placeIndex >= 0) {
      for (final item in cart[placeIndex].items) {
        if (item.productId == product.id || item.name == product.name) {
          return item.quantity;
        }
      }
    }
    for (final place in cart) {
      for (final item in place.items) {
        if (item.productId == product.id) {
          return item.quantity;
        }
      }
    }
    return 0.0;
  }

  static (int placeIndex, int itemIndex) _findInCart(
    List<ShopPlace> cart,
    CatalogProduct product,
  ) {
    final categoryTitle = categoryTitleFor(product);
    final storeName = storeNameFor(product);

    final placeIndex = cart.indexWhere(
      (p) => p.name == storeName && p.category == categoryTitle,
    );
    if (placeIndex >= 0) {
      final itemIndex = cart[placeIndex].items.indexWhere(
        (item) => item.productId == product.id || item.name == product.name,
      );
      return (placeIndex, itemIndex);
    }

    for (int pIdx = 0; pIdx < cart.length; pIdx++) {
      final iIdx = cart[pIdx].items.indexWhere(
        (item) => item.productId == product.id,
      );
      if (iIdx >= 0) return (pIdx, iIdx);
    }
    return (-1, -1);
  }

  static void addToCart(BuildContext context, CatalogProduct product) {
    final categoryTitle = categoryTitleFor(product);
    final storeName = storeNameFor(product);

    if (!isStoreOpen(product)) {
      AppSnackbar.error(
        context,
        'متجر "$storeName" مغلق حالياً ولا يمكن إضافة طلبات منه',
      );
      return;
    }

    if (!getIt.isRegistered<ShopCubit>()) {
      AppSnackbar.error(context, 'تعذر الوصول إلى سلة التسوق');
      return;
    }

    final shopCubit = getIt<ShopCubit>();
    final (placeIndex, itemIndex) = _findInCart(shopCubit.state.cart, product);
    if (placeIndex >= 0 && itemIndex >= 0) {
      shopCubit.updateItemQuantity(placeIndex, itemIndex, 1);
      AppSnackbar.success(context, 'تمت زيادة كمية "${product.name}" في السلة');
      return;
    }

    final unitList = kCategoryUnits[categoryTitle];
    final unit =
        (unitList != null && unitList.isNotEmpty) ? unitList.first : 'قطعة';

    final item = ShopItem(
      name: product.name,
      quantity: 1.0,
      unit: unit,
      imgUrl: product.imgUrl.isNotEmpty ? product.imgUrl : null,
      price: product.effectivePrice,
      compareAtPrice: product.compareAtPrice ?? product.price,
      productId: product.id,
    );

    shopCubit.addOrMergePlace(storeName, [item], category: categoryTitle);
    AppSnackbar.success(context, 'تمت إضافة "${product.name}" إلى السلة');
  }

  static void increment(BuildContext context, CatalogProduct product) {
    if (!isStoreOpen(product)) {
      final storeName = storeNameFor(product);
      AppSnackbar.error(
        context,
        'متجر "$storeName" مغلق حالياً ولا يمكن إضافة طلبات منه',
      );
      return;
    }

    if (!getIt.isRegistered<ShopCubit>()) {
      AppSnackbar.error(context, 'تعذر الوصول إلى سلة التسوق');
      return;
    }

    final shopCubit = getIt<ShopCubit>();
    final (placeIndex, itemIndex) = _findInCart(shopCubit.state.cart, product);
    if (placeIndex >= 0 && itemIndex >= 0) {
      shopCubit.updateItemQuantity(placeIndex, itemIndex, 1);
    } else {
      addToCart(context, product);
    }
  }

  static void decrement(BuildContext context, CatalogProduct product) {
    if (!getIt.isRegistered<ShopCubit>()) return;

    final shopCubit = getIt<ShopCubit>();
    final cart = shopCubit.state.cart;
    final (placeIndex, itemIndex) = _findInCart(cart, product);
    if (placeIndex < 0 || itemIndex < 0) return;

    final existingItem = cart[placeIndex].items[itemIndex];
    final step = kWholeUnitOnlyUnits.contains(existingItem.unit) ? 1.0 : 0.5;
    if (existingItem.quantity - step <= 0) {
      shopCubit.removeItem(placeIndex, itemIndex);
    } else {
      shopCubit.updateItemQuantity(placeIndex, itemIndex, -1);
    }
  }
}
