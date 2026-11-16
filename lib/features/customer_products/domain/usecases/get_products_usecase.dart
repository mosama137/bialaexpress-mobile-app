import '../../../../core/network/result.dart';
import '../entities/catalog_product.dart';
import '../repositories/products_repository.dart';

class GetProductsUseCase {
  final ProductsRepository _repository;

  GetProductsUseCase(this._repository);

  Future<Result<CatalogProductBatch>> call(
    String category, {
    int? storeId,
    String? cacheId,
  }) =>
      _repository.getProducts(category, storeId: storeId, cacheId: cacheId);
}
