import 'package:dio/dio.dart';

import '../../../../core/models/store_summary.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/map_dio_error.dart';
import '../../../../core/network/result.dart';
import '../models/store_models.dart';

class StoreRemoteDataSource {
  final ApiClient _apiClient;

  StoreRemoteDataSource(this._apiClient);

  Future<Result<StoreSummary>> getProfile() async {
    try {
      final response = await _apiClient.dio.get(ApiEndpoints.storeProfile);
      final data = response.data['data'];
      if (data is Map<String, dynamic> && data['store'] is Map<String, dynamic>) {
        return Success(StoreSummary.fromJson(data['store'] as Map<String, dynamic>));
      }
      return const Failure('تعذر تحميل بيانات المتجر');
    } on DioException catch (e) {
      return Failure(mapDioError(e, fallbackMessage: 'تعذر تحميل بيانات المتجر'));
    } catch (_) {
      return const Failure('تعذر تحميل بيانات المتجر');
    }
  }

  Future<Result<List<StoreOrderModel>>> getOrders({
    required String tab,
    int page = 1,
    int limit = 30,
  }) async {
    try {
      final response = await _apiClient.dio.get(
        ApiEndpoints.storeOrders,
        queryParameters: {'tab': tab, 'page': page, 'limit': limit},
      );
      final data = response.data['data'];
      final rawOrders =
          data is Map<String, dynamic> ? (data['orders'] as List? ?? const []) : const [];
      return Success(
        rawOrders
            .whereType<Map<String, dynamic>>()
            .map(StoreOrderModel.fromJson)
            .toList(),
      );
    } on DioException catch (e) {
      return Failure(mapDioError(e, fallbackMessage: 'تعذر تحميل طلبات المتجر'));
    } catch (_) {
      return const Failure('تعذر تحميل طلبات المتجر');
    }
  }

  Future<Result<DateTime>> markOrderPrepared(int shopOrderId) async {
    try {
      final response = await _apiClient.dio.post(
        ApiEndpoints.storeOrderPrepared(shopOrderId),
      );
      final data = response.data['data'];
      final rawPrepared = data is Map ? data['preparedAt']?.toString() : null;
      final parsed = rawPrepared != null
          ? DateTime.tryParse(rawPrepared)?.toLocal() ?? DateTime.now()
          : DateTime.now();
      return Success(parsed);
    } on DioException catch (e) {
      return Failure(mapDioError(e, fallbackMessage: 'تعذر تأكيد تجهيز الطلب'));
    } catch (_) {
      return const Failure('تعذر تأكيد تجهيز الطلب');
    }
  }

  Future<Result<List<StoreSubcategoryModel>>> getSubcategories() async {
    try {
      final response = await _apiClient.dio.get(ApiEndpoints.storeSubcategories);
      final raw = response.data['data'];
      final list = raw is List ? raw : const [];
      return Success(
        list
            .whereType<Map<String, dynamic>>()
            .map(StoreSubcategoryModel.fromJson)
            .toList(),
      );
    } on DioException catch (e) {
      return Failure(mapDioError(e, fallbackMessage: 'تعذر تحميل التصنيفات'));
    } catch (_) {
      return const Failure('تعذر تحميل التصنيفات');
    }
  }

  Future<Result<List<StoreProductModel>>> getProducts({
    String? search,
    int? subcategoryId,
  }) async {
    try {
      final query = <String, dynamic>{};
      if (search != null && search.trim().isNotEmpty) query['search'] = search.trim();
      if (subcategoryId != null) query['subcategoryId'] = subcategoryId;
      final response = await _apiClient.dio.get(
        ApiEndpoints.storeProducts,
        queryParameters: query.isEmpty ? null : query,
      );
      final data = response.data['data'];
      final rawItems =
          data is Map<String, dynamic> ? (data['items'] as List? ?? const []) : const [];
      return Success(
        rawItems
            .whereType<Map<String, dynamic>>()
            .map(StoreProductModel.fromJson)
            .toList(),
      );
    } on DioException catch (e) {
      return Failure(mapDioError(e, fallbackMessage: 'تعذر تحميل المنتجات'));
    } catch (_) {
      return const Failure('تعذر تحميل المنتجات');
    }
  }

  Future<Result<void>> createProduct({
    required String name,
    String? price,
    String? compareAtPrice,
    int? subcategoryId,
    bool isActive = true,
    String? imagePath,
  }) async {
    try {
      final fields = <String, dynamic>{
        'name': name.trim(),
        'isActive': isActive.toString(),
        if (price != null && price.trim().isNotEmpty) 'price': price.trim(),
        if (compareAtPrice != null && compareAtPrice.trim().isNotEmpty)
          'compareAtPrice': compareAtPrice.trim(),
        if (subcategoryId != null) 'subcategoryId': subcategoryId.toString(),
      };
      if (imagePath != null && imagePath.isNotEmpty) {
        fields['image'] = await MultipartFile.fromFile(imagePath);
      }
      final formData = FormData.fromMap(fields);
      await _apiClient.dio.post(
        ApiEndpoints.storeProducts,
        data: formData,
        options: Options(contentType: 'multipart/form-data'),
      );
      return const Success(null);
    } on DioException catch (e) {
      return Failure(mapDioError(e, fallbackMessage: 'تعذر إضافة المنتج'));
    } catch (_) {
      return const Failure('تعذر إضافة المنتج');
    }
  }

  Future<Result<void>> updateProduct(
    int id, {
    required String name,
    String? price,
    String? compareAtPrice,
    int? subcategoryId,
    bool? isActive,
    String? imagePath,
    bool removeImage = false,
  }) async {
    try {
      final fields = <String, dynamic>{
        'name': name.trim(),
        'price': price?.trim() ?? '',
        'compareAtPrice': compareAtPrice?.trim() ?? '',
        'subcategoryId': subcategoryId?.toString() ?? '',
        if (isActive != null) 'isActive': isActive.toString(),
        if (removeImage) 'removeImage': 'true',
      };
      if (imagePath != null && imagePath.isNotEmpty) {
        fields['image'] = await MultipartFile.fromFile(imagePath);
      }
      final formData = FormData.fromMap(fields);
      await _apiClient.dio.post(
        ApiEndpoints.storeProductById(id),
        data: formData,
        options: Options(contentType: 'multipart/form-data'),
      );
      return const Success(null);
    } on DioException catch (e) {
      return Failure(mapDioError(e, fallbackMessage: 'تعذر تحديث المنتج'));
    } catch (_) {
      return const Failure('تعذر تحديث المنتج');
    }
  }

  Future<Result<void>> toggleProductStatus(int id, bool isActive) async {
    try {
      await _apiClient.dio.post(
        ApiEndpoints.storeProductStatus,
        data: {'id': id, 'isActive': isActive},
      );
      return const Success(null);
    } on DioException catch (e) {
      return Failure(mapDioError(e, fallbackMessage: 'تعذر تحديث حالة المنتج'));
    } catch (_) {
      return const Failure('تعذر تحديث حالة المنتج');
    }
  }

  Future<Result<void>> setProductOffer(
    int id, {
    required String offerPrice,
    DateTime? offerExpiresAt,
  }) async {
    try {
      await _apiClient.dio.post(
        ApiEndpoints.storeProductOffer(id),
        data: {
          'offerPrice': offerPrice.trim(),
          if (offerExpiresAt != null)
            'offerExpiresAt': offerExpiresAt.toUtc().toIso8601String(),
        },
      );
      return const Success(null);
    } on DioException catch (e) {
      return Failure(mapDioError(e, fallbackMessage: 'تعذر حفظ العرض'));
    } catch (_) {
      return const Failure('تعذر حفظ العرض');
    }
  }

  Future<Result<void>> deleteProductOffer(int id) async {
    try {
      await _apiClient.dio.delete(ApiEndpoints.storeProductOffer(id));
      return const Success(null);
    } on DioException catch (e) {
      return Failure(mapDioError(e, fallbackMessage: 'تعذر حذف العرض'));
    } catch (_) {
      return const Failure('تعذر حذف العرض');
    }
  }

  Future<Result<void>> deleteProduct(int id) async {
    try {
      await _apiClient.dio.delete(ApiEndpoints.storeProductById(id));
      return const Success(null);
    } on DioException catch (e) {
      return Failure(mapDioError(e, fallbackMessage: 'تعذر حذف المنتج'));
    } catch (_) {
      return const Failure('تعذر حذف المنتج');
    }
  }
}
