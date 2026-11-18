import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../domain/entities/catalog_product.dart';
import '../../domain/repositories/products_repository.dart';
import '../datasources/products_remote_datasource.dart';

@LazySingleton(as: ProductsRepository)
class ProductsRepositoryImpl implements ProductsRepository {
  final ProductsRemoteDataSource _remote;

  ProductsRepositoryImpl(this._remote);

  @override
  Future<Result<CatalogProductBatch>> getProducts(
    String category, {
    int? storeId,
    String? cacheId,
  }) async {
    try {
      final res = await _remote.getProducts(category, storeId: storeId, cacheId: cacheId);
      if (res.isNotModified) {
        return Success(CatalogProductBatch(isNotModified: true, cacheId: cacheId));
      }
      return Success(CatalogProductBatch(
        isNotModified: false,
        cacheId: res.cacheId,
        products: res.products.map((product) => product.toEntity()).toList(),
      ));
    } catch (error) {
      return Failure(_mapError(error));
    }
  }

  @override
  Future<Result<List<CatalogProduct>>> getOffers() async {
    try {
      final models = await _remote.getOffers();
      return Success(models.map((m) => m.toEntity()).toList());
    } catch (error) {
      return Failure(_mapError(error));
    }
  }

  String _mapError(Object error) {
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        return 'تحقق من اتصال الإنترنت';
      }
    }
    return 'تعذر تحميل المنتجات';
  }
}
