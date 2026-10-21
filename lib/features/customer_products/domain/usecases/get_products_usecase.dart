import '../../../../core/network/result.dart';
import '../entities/catalog_product.dart';
import '../repositories/products_repository.dart';

class GetProductsUseCase {
  final ProductsRepository _repository;

  GetProductsUseCase(this._repository);

  Future<Result<List<CatalogProduct>>> call(String category) =>
      _repository.getProducts(category);
}
