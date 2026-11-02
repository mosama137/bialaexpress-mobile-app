import 'package:dio/dio.dart';
import '../../../../core/network/result.dart';
import '../../domain/entities/catalog_product.dart';
import '../../domain/repositories/products_repository.dart';
import '../datasources/products_remote_datasource.dart';

class ProductsRepositoryImpl implements ProductsRepository {
  final ProductsRemoteDataSource _remote;

  ProductsRepositoryImpl(this._remote);

  @override
  Future<Result<List<CatalogProduct>>> getProducts(String category, {int? storeId}) async {
    try {
      final products = await _remote.getProducts(category, storeId: storeId);
      return Success(products.map((product) => product.toEntity()).toList());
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
