import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/features/customer_products/domain/entities/catalog_product.dart';
import 'package:tawseel/features/customer_products/domain/product_search.dart';

CatalogProduct _product(int id, String name) => CatalogProduct(
  id: id,
  category: 'SUPERMARKET',
  name: name,
  imgUrl: 'https://example.test/$id.webp',
);

void main() {
  test('normalizes Arabic letters, diacritics and tatweel', () {
    expect(normalizeProductSearchText('  أَسْأَلُ  '), 'اسال');
    expect(normalizeProductSearchText('مَارْكَة'), 'ماركه');
    expect(normalizeProductSearchText('مصطفى'), 'مصطفي');
    expect(normalizeProductSearchText('مؤن'), 'مون');
    expect(normalizeProductSearchText('شـاي'), 'شاي');
    expect(normalizeProductSearchText('MILK'), 'milk');
  });

  test('returns starts-with matches before contains matches', () {
    final products = [
      _product(1, 'حليب المراعي'),
      _product(2, 'لبن'),
      _product(3, 'شاي حليب'),
    ];

    final results = searchCatalogProducts(products, 'حليب');

    expect(results.map((product) => product.id), [1, 3]);
  });

  test('ignores an empty query, caps results and matches free text', () {
    final products = [
      for (var index = 0; index < 12; index++) _product(index, 'منتج $index'),
    ];

    expect(searchCatalogProducts(products, '   '), isEmpty);
    expect(searchCatalogProducts(products, 'منتج'), hasLength(8));
    expect(searchCatalogProducts(products, 'غير موجود'), isEmpty);
  });
}
