import 'package:flutter/material.dart';

import 'cubit/shop_state.dart';

typedef ShopCategoryMeta = ({
  String title,

  /// Backend category key used by the store-names API — null for `اخرى`,
  /// which has no admin-managed store names.
  String? apiCategory,

  /// Hint shown on the store picker for this category.
  String? storePickerLabel,
  String subtitle,
  String imageAsset,

  /// Label above the item-name field, tailored to the category.
  String itemLabel,

  /// Hint inside the item-name field, tailored to the category.
  String itemHint,
  IconData? icon,
  String? svg,
});

// Material Icons has no peanuts/nuts glyph — تسالي uses a dedicated SVG.
const List<ShopCategoryMeta> kShopCategories = [
  (
    title: 'سوبرماركت',
    apiCategory: 'SUPERMARKET',
    storePickerLabel: 'اختر الماركت',
    subtitle: 'مواد غذائية ومنتجات منزلية',
    itemLabel: 'اسم المنتج',
    itemHint: 'أدخل اسم المنتج',
    imageAsset: 'assets/images/grocery.webp',
    icon: Icons.storefront_outlined,
    svg: null,
  ),
  (
    title: 'صيدلية',
    apiCategory: 'PHARMACY',
    storePickerLabel: 'اختر الصيدلية',
    subtitle: 'أدوية ومستلزمات طبية',
    itemLabel: 'اسم الدواء',
    itemHint: 'أدخل اسم الدواء',
    imageAsset: 'assets/images/pharmacy.webp',
    icon: Icons.local_pharmacy_outlined,
    svg: null,
  ),
  (
    title: 'خضروات',
    apiCategory: 'VEGETABLES',
    storePickerLabel: 'اختر محل الخضار',
    subtitle: 'خضروات وفواكه طازجة',
    itemLabel: 'اسم الصنف',
    itemHint: 'أدخل اسم الصنف',
    imageAsset: 'assets/images/vegetables.webp',
    icon: Icons.eco_outlined,
    svg: null,
  ),
  (
    title: 'مطعم',
    apiCategory: 'RESTAURANT',
    storePickerLabel: 'اختر المطعم',
    subtitle: 'وجبات جاهزة',
    itemLabel: 'اسم الوجبة',
    itemHint: 'أدخل اسم الوجبة',
    imageAsset: 'assets/images/restaurant.webp',
    icon: Icons.restaurant_outlined,
    svg: null,
  ),
  (
    title: 'تسالي',
    apiCategory: 'NUTS',
    storePickerLabel: 'اختر محل التسالي',
    subtitle: 'لب ومكسرات وتسالي',
    itemLabel: 'اسم الصنف',
    itemHint: 'أدخل اسم الصنف',
    imageAsset: 'assets/images/nuts.webp',
    icon: null,
    svg: 'assets/images/peanut.svg',
  ),
  (
    title: 'اخرى',
    apiCategory: null,
    storePickerLabel: null,
    subtitle: 'اكتب اسم المكان بنفسك',
    itemLabel: 'اسم المنتج',
    itemHint: 'أدخل اسم المنتج',
    imageAsset: 'assets/images/other.webp',
    icon: Icons.more_horiz_rounded,
    svg: null,
  ),
];

/// Looks up the category matching a cart place's name — null for a custom
/// "اخرى" place the user typed themselves, which has no fixed icon.
ShopCategoryMeta? shopCategoryMetaFor(String placeName) {
  for (final category in kShopCategories) {
    if (category.title == placeName) return category;
  }
  return null;
}

/// Number of cart rows per home category, used for the category-card badge.
/// Custom `اخرى` places have no fixed category key, so they are not counted.
Map<String, int> shopCartItemCounts(Iterable<ShopPlace> cart) {
  final counts = <String, int>{};
  for (final place in cart) {
    final meta = shopCategoryMetaFor(place.category ?? place.name);
    if (meta == null) continue;
    counts.update(
      meta.title,
      (value) => value + place.items.length,
      ifAbsent: () => place.items.length,
    );
  }
  return counts;
}
