import '../../../core/di/injection.dart';
import '../../../core/network/api_client.dart';
import '../../../core/services/storage_service.dart';
import '../data/datasources/products_remote_datasource.dart';
import '../data/repositories/products_repository_impl.dart';
import '../domain/usecases/get_products_usecase.dart';
import 'cubit/product_catalog_cubit.dart';

ProductCatalogCubit createProductCatalogCubit() {
  if (!getIt.isRegistered<ApiClient>() ||
      !getIt.isRegistered<StorageService>()) {
    return ProductCatalogCubit.empty();
  }

  return ProductCatalogCubit(
    GetProductsUseCase(
      ProductsRepositoryImpl(
        ProductsRemoteDataSourceImpl(getIt<ApiClient>()),
      ),
    ),
    getIt<StorageService>(),
  );
}
