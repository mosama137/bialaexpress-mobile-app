import '../../../../core/network/result.dart';
import '../entities/catalog_product.dart';

abstract class ProductsRepository {
  Future<Result<List<CatalogProduct>>> getProducts(String category, {int? storeId});
}
