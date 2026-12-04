import 'package:flutter/material.dart';

import 'cubit/shop_state.dart';

typedef ShopCategoryMeta = ({
  String title,

  /// Backend category key used by the store-names API — null for
  /// `محلات اخرى`, which has no admin-managed store names.
  String? apiCategory,

  /// Hint shown on the store picker for this category.
  String? storePickerLabel,

  /// Hint shown inside the store-selection search bar for this category.
  String searchHint,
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
    searchHint: 'ابحث عن اسم السوبرماركت / الماركت...',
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
    searchHint: 'ابحث عن اسم الصيدلية...',
    subtitle: 'أدوية ومستلزمات طبية',
    itemLabel: 'اسم الدواء',
    itemHint: 'أدخل اسم الدواء',
    imageAsset: 'assets/images/pharmacy.webp',
    icon: Icons.local_pharmacy_outlined,
    svg: null,
  ),
  (
    title: 'خضار وفاكهة',
    apiCategory: 'VEGETABLES',
    storePickerLabel: 'اختر محل الخضروات والفاكهة',
    searchHint: 'ابحث عن محل الخضار والفاكهة...',
    subtitle: 'خضار وفاكهة طازجة',
    itemLabel: 'اسم الصنف',
    itemHint: 'أدخل اسم الصنف',
    imageAsset: 'assets/images/vegetables.webp',
    icon: Icons.eco_outlined,
    svg: null,
  ),
  (
    title: 'مطاعم',
    apiCategory: 'RESTAURANT',
    storePickerLabel: 'اختر المطعم',
    searchHint: 'ابحث عن اسم المطعم...',
    subtitle: 'وجبات جاهزة',
    itemLabel: 'اسم الوجبة',
    itemHint: 'أدخل اسم الوجبة',
    imageAsset: 'assets/images/restaurant.webp',
    icon: Icons.restaurant_outlined,
    svg: null,
  ),
  (
    title: 'تسالي ومشروبات',
    apiCategory: 'NUTS',
    storePickerLabel: 'اختر محل التسالي والمشروبات',
    searchHint: 'ابحث عن محل التسالي...',
    subtitle: 'لب ومكسرات ومشروبات',
    itemLabel: 'اسم الصنف',
    itemHint: 'أدخل اسم الصنف',
    imageAsset: 'assets/images/nuts.webp',
    icon: null,
    svg: 'assets/images/peanut.svg',
  ),
  (
    title: 'مخبوزات',
    apiCategory: 'BAKERY',
    storePickerLabel: 'اختر المخبز',
    searchHint: 'ابحث عن اسم المخبز...',
    subtitle: 'خبز وحلويات طازجة',
    itemLabel: 'اسم المنتج',
    itemHint: 'أدخل اسم المنتج',
    imageAsset: 'assets/images/bakery.webp',
    icon: Icons.bakery_dining_outlined,
    svg: null,
  ),
  (
    title: 'ألبان ومنتجاتها',
    apiCategory: 'DAIRY',
    storePickerLabel: 'اختر محل الألبان ومنتجاتها',
    searchHint: 'ابحث عن محل الألبان...',
    subtitle: 'حليب وأجبان طازجة',
    itemLabel: 'اسم المنتج',
    itemHint: 'أدخل اسم المنتج',
    imageAsset: 'assets/images/dairy.webp',
    icon: Icons.local_drink_outlined,
    svg: null,
  ),
  (
    title: 'عناية شخصية',
    apiCategory: 'CARE',
    storePickerLabel: 'اختر محل عناية شخصية',
    searchHint: 'ابحث عن محل العناية الشخصية...',
    subtitle: 'عناية شخصية ومستلزمات يومية',
    itemLabel: 'اسم المنتج',
    itemHint: 'أدخل اسم المنتج',
    imageAsset: 'assets/images/care.webp',
    icon: Icons.spa_outlined,
    svg: null,
  ),
  (
    title: 'محلات اخرى',
    apiCategory: 'OTHER',
    storePickerLabel: 'اختر المحل',
    searchHint: 'ابحث عن اسم المحل...',
    subtitle: 'اكتب اسم المكان بنفسك أو اختر من المحلات',
    itemLabel: 'اسم المنتج',
    itemHint: 'أدخل اسم المنتج',
    imageAsset: 'assets/images/other.webp',
    icon: Icons.more_horiz_rounded,
    svg: null,
  ),
];

const _legacyShopCategoryKeys = {
  'خضروات': 'VEGETABLES',
  'خضار وفاكهة بلال': 'VEGETABLES',
  'مطعم': 'RESTAURANT',
  'تسالي': 'NUTS',
};

/// Looks up the category matching a cart place's name — null for a custom
/// "محلات اخرى" place the user typed themselves, which has no fixed icon. Legacy
/// titles remain readable for carts saved before the category rename.
ShopCategoryMeta? shopCategoryMetaFor(String placeName) {
  for (final category in kShopCategories) {
    if (category.title == placeName || category.apiCategory == placeName) return category;
  }
  final legacyKey = _legacyShopCategoryKeys[placeName];
  if (legacyKey != null) {
    for (final category in kShopCategories) {
      if (category.apiCategory == legacyKey) return category;
    }
  }
  return null;
}

/// Number of cart rows per home category, used for the category-card badge.
/// Custom `محلات اخرى` places have no fixed category key, so they are not counted.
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
