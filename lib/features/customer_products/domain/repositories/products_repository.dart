import '../../../../core/network/result.dart';
import '../entities/catalog_product.dart';

abstract class ProductsRepository {
  Future<Result<CatalogProductBatch>> getProducts(
    String category, {
    int? storeId,
    String? cacheId,
  });

  Future<Result<List<CatalogProduct>>> getOffers();
}
