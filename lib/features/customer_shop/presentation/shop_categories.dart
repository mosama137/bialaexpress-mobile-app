import 'package:flutter/material.dart';

typedef ShopCategoryMeta = ({
  String title,
  String subtitle,
  IconData? icon,
  String? svg,
});

// Material Icons has no peanuts/nuts glyph — مقلة uses a dedicated SVG.
const List<ShopCategoryMeta> kShopCategories = [
  (
    title: 'سوبرماركت',
    subtitle: 'مواد غذائية ومنتجات منزلية',
    icon: Icons.storefront_outlined,
    svg: null,
  ),
  (
    title: 'صيدلية',
    subtitle: 'أدوية ومستلزمات طبية',
    icon: Icons.local_pharmacy_outlined,
    svg: null,
  ),
  (
    title: 'خضروات',
    subtitle: 'خضروات وفواكه طازجة',
    icon: Icons.eco_outlined,
    svg: null,
  ),
  (
    title: 'مطعم',
    subtitle: 'وجبات جاهزة',
    icon: Icons.restaurant_outlined,
    svg: null,
  ),
  (
    title: 'مقلة',
    subtitle: 'مأكولات مقلية',
    icon: null,
    svg: 'assets/images/peanut.svg',
  ),
  (
    title: 'اخرى',
    subtitle: 'اكتب اسم المكان بنفسك',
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
