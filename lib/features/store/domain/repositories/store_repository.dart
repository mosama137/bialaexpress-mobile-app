import '../../../../core/models/store_summary.dart';
import '../../../../core/network/result.dart';
import '../../data/models/store_models.dart';

/// Domain contract for store-role operations so presentation Cubits depend on
/// abstractions rather than concrete Dio data sources.
abstract interface class StoreRepository {
  Future<Result<StoreSummary>> getProfile();
  Future<Result<List<StoreOrderModel>>> getOrders({
    required String tab,
    int page = 1,
    int limit = 30,
  });
  Future<Result<DateTime>> markOrderPrepared(int shopOrderId);
  Future<Result<List<StoreSubcategoryModel>>> getSubcategories();
  Future<Result<List<StoreProductModel>>> getProducts({
    String? search,
    int? subcategoryId,
  });
  Future<Result<void>> createProduct({
    required String name,
    String? price,
    String? compareAtPrice,
    int? subcategoryId,
    bool isActive = true,
    String? imagePath,
  });
  Future<Result<void>> updateProduct(
    int id, {
    required String name,
    String? price,
    String? compareAtPrice,
    int? subcategoryId,
    bool? isActive,
    String? imagePath,
    bool removeImage = false,
  });
  Future<Result<void>> toggleProductStatus(int id, bool isActive);
  Future<Result<void>> setProductOffer(
    int id, {
    required String offerPrice,
    DateTime? offerExpiresAt,
  });
  Future<Result<void>> deleteProductOffer(int id);
  Future<Result<void>> deleteProduct(int id);
}
