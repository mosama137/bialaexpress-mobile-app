import '../../../../core/models/store_summary.dart';
import '../../../../core/network/result.dart';
import '../../domain/repositories/store_repository.dart';
import '../datasources/store_remote_datasource.dart';
import '../models/store_models.dart';

class StoreRepositoryImpl implements StoreRepository {
  final StoreRemoteDataSource _remote;

  StoreRepositoryImpl(this._remote);

  @override
  Future<Result<StoreSummary>> getProfile() => _remote.getProfile();

  @override
  Future<Result<List<StoreOrderModel>>> getOrders({
    required String tab,
    int page = 1,
    int limit = 30,
  }) => _remote.getOrders(tab: tab, page: page, limit: limit);

  @override
  Future<Result<DateTime>> markOrderPrepared(int shopOrderId) =>
      _remote.markOrderPrepared(shopOrderId);

  @override
  Future<Result<List<StoreSubcategoryModel>>> getSubcategories() =>
      _remote.getSubcategories();

  @override
  Future<Result<List<StoreProductModel>>> getProducts({
    String? search,
    int? subcategoryId,
  }) => _remote.getProducts(search: search, subcategoryId: subcategoryId);

  @override
  Future<Result<void>> createProduct({
    required String name,
    String? price,
    String? compareAtPrice,
    int? subcategoryId,
    bool isActive = true,
    String? imagePath,
  }) => _remote.createProduct(
    name: name,
    price: price,
    compareAtPrice: compareAtPrice,
    subcategoryId: subcategoryId,
    isActive: isActive,
    imagePath: imagePath,
  );

  @override
  Future<Result<void>> updateProduct(
    int id, {
    required String name,
    String? price,
    String? compareAtPrice,
    int? subcategoryId,
    bool? isActive,
    String? imagePath,
    bool removeImage = false,
  }) => _remote.updateProduct(
    id,
    name: name,
    price: price,
    compareAtPrice: compareAtPrice,
    subcategoryId: subcategoryId,
    isActive: isActive,
    imagePath: imagePath,
    removeImage: removeImage,
  );

  @override
  Future<Result<void>> toggleProductStatus(int id, bool isActive) =>
      _remote.toggleProductStatus(id, isActive);

  @override
  Future<Result<void>> setProductOffer(
    int id, {
    required String offerPrice,
    DateTime? offerExpiresAt,
  }) => _remote.setProductOffer(
    id,
    offerPrice: offerPrice,
    offerExpiresAt: offerExpiresAt,
  );

  @override
  Future<Result<void>> deleteProductOffer(int id) =>
      _remote.deleteProductOffer(id);

  @override
  Future<Result<void>> deleteProduct(int id) => _remote.deleteProduct(id);
}
