import 'entities/catalog_product.dart';

String normalizeProductSearchText(String value) {
  var normalized = value.trim().toLowerCase();
  normalized = normalized.replaceAll(
    RegExp(r'[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]'),
    '',
  );
  normalized = normalized
      .replaceAll(RegExp('[أإآٱ]'), 'ا')
      .replaceAll('ة', 'ه')
      .replaceAll('ى', 'ي')
      .replaceAll('ؤ', 'و')
      .replaceAll('ئ', 'ي');
  return normalized.replaceAll(RegExp(r'\s+'), ' ');
}

List<CatalogProduct> searchCatalogProducts(
  List<CatalogProduct> products,
  String query, {
  int limit = 8,
}) {
  final normalizedQuery = normalizeProductSearchText(query);
  if (normalizedQuery.isEmpty) return const [];

  final startsWith = <CatalogProduct>[];
  final contains = <CatalogProduct>[];

  for (final product in products) {
    final normalizedName = normalizeProductSearchText(product.name);
    if (normalizedName.startsWith(normalizedQuery)) {
      startsWith.add(product);
    } else if (normalizedName.contains(normalizedQuery)) {
      contains.add(product);
    }
  }

  return [...startsWith, ...contains].take(limit).toList();
}
