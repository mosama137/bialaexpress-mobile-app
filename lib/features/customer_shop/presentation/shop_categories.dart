import 'package:flutter/material.dart';

typedef ShopCategoryMeta = ({
  String title,
  /// Backend category key used by the store-names API — null for `اخرى`,
  /// which has no admin-managed store names.
  String? apiCategory,
  /// Hint shown on the store picker for this category.
  String? storePickerLabel,
  String subtitle,
  String imageAsset,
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
    imageAsset: 'assets/images/grocery.webp',
    icon: Icons.storefront_outlined,
    svg: null,
  ),
  (
    title: 'صيدلية',
    apiCategory: 'PHARMACY',
    storePickerLabel: 'اختر الصيدلية',
    subtitle: 'أدوية ومستلزمات طبية',
    imageAsset: 'assets/images/pharmacy.webp',
    icon: Icons.local_pharmacy_outlined,
    svg: null,
  ),
  (
    title: 'خضروات',
    apiCategory: 'VEGETABLES',
    storePickerLabel: 'اختر محل الخضار',
    subtitle: 'خضروات وفواكه طازجة',
    imageAsset: 'assets/images/vegetables.webp',
    icon: Icons.eco_outlined,
    svg: null,
  ),
  (
    title: 'مطعم',
    apiCategory: 'RESTAURANT',
    storePickerLabel: 'اختر المطعم',
    subtitle: 'وجبات جاهزة',
    imageAsset: 'assets/images/restaurant.webp',
    icon: Icons.restaurant_outlined,
    svg: null,
  ),
  (
    title: 'تسالي',
    apiCategory: 'NUTS',
    storePickerLabel: 'اختر محل التسالي',
    subtitle: 'لب ومكسرات وتسالي',
    imageAsset: 'assets/images/nuts.webp',
    icon: null,
    svg: 'assets/images/peanut.svg',
  ),
  (
    title: 'اخرى',
    apiCategory: null,
    storePickerLabel: null,
    subtitle: 'اكتب اسم المكان بنفسك',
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
