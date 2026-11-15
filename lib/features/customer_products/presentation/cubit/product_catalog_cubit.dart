import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/result.dart';
import '../../../../core/services/storage_service.dart';
import '../../data/models/catalog_product_model.dart';
import '../../domain/entities/catalog_product.dart';
import '../../domain/usecases/get_products_usecase.dart';
import 'product_catalog_state.dart';

class ProductCatalogCubit extends Cubit<ProductCatalogState> {
  static const cacheTtl = Duration(hours: 24);

  final GetProductsUseCase? _getProductsUseCase;
  final StorageService? _storageService;
  Future<void>? _inFlight;
  String? _inFlightCategory;
  int? _inFlightStoreId;
  int _requestGeneration = 0;

  ProductCatalogCubit(this._getProductsUseCase, this._storageService)
      : super(const ProductCatalogState());

  ProductCatalogCubit.empty() : this(null, null);

  Future<void> load(String? category, {int? storeId, bool forceRefresh = false}) {
    final useCase = _getProductsUseCase;
    final storage = _storageService;
    if (useCase == null || storage == null) return Future.value();

    if (category == null || category.isEmpty) {
      _requestGeneration++;
      emit(const ProductCatalogState(status: ProductCatalogStatus.loaded));
      return Future.value();
    }

    final isDifferentCategory = state.category != category;
    final isDifferentStore = state.storeId != storeId;
    if (isDifferentCategory || isDifferentStore) {
      _requestGeneration++;
    }

    final cached = _readCache(category, storeId);
    final currentIsFresh = state.category == category &&
        state.storeId == storeId &&
        state.status == ProductCatalogStatus.loaded &&
        state.fetchedAt != null &&
        _isFresh(state.fetchedAt!);

    if (!forceRefresh && currentIsFresh) return Future.value();

    if (_inFlight != null && _inFlightCategory == category && _inFlightStoreId == storeId) {
      return _inFlight!;
    }

    if (cached != null) {
      final isFresh = _isFresh(cached.fetchedAt);
      emit(
        ProductCatalogState(
          status: ProductCatalogStatus.loaded,
          category: category,
          storeId: storeId,
          products: cached.products,
          fetchedAt: cached.fetchedAt,
          isRefreshing: !isFresh || forceRefresh,
        ),
      );
      if (isFresh && !forceRefresh) return Future.value();
    } else {
      emit(
        ProductCatalogState(
          status: ProductCatalogStatus.loading,
          category: category,
          storeId: storeId,
        ),
      );
    }

    final future = _fetch(category, storeId, cached, useCase);
    _inFlight = future;
    _inFlightCategory = category;
    _inFlightStoreId = storeId;
    return future.whenComplete(() {
      if (identical(_inFlight, future)) {
        _inFlight = null;
        _inFlightCategory = null;
        _inFlightStoreId = null;
      }
    });
  }

  Future<void> _fetch(
    String category,
    int? storeId,
    _CachedCatalog? cached,
    GetProductsUseCase useCase,
  ) async {
    final generation = ++_requestGeneration;
    final result = await useCase(category, storeId: storeId);
    if (isClosed || generation != _requestGeneration) return;

    switch (result) {
      case Success(data: final products):
        final now = DateTime.now();
        try {
          await _storageService!.saveProductCatalogJson(
            category,
            jsonEncode({
              'version': 1,
              'fetchedAt': now.toIso8601String(),
              'storeId': storeId,
              'items': products
                  .map(
                    (product) => {
                      'id': product.id,
                      'category': product.category,
                      'subcategoryId': product.subcategoryId,
                      'subcategoryName': product.subcategoryName,
                      'storeId': product.storeId,
                      'name': product.name,
                      'imgUrl': product.imgUrl,
                      'price': product.price,
                      'compareAtPrice': product.compareAtPrice,
                      'offerPrice': product.offerPrice,
                      'offerExpiresAt': product.offerExpiresAt?.toIso8601String(),
                      'isOfferActive': product.isOfferActive,
                    },
                  )
                  .toList(),
            }),
            storeId,
          );
        } catch (_) {
          // A cache write failure must not hide a fresh server response.
        }
        if (isClosed || generation != _requestGeneration) return;
        emit(
          ProductCatalogState(
            status: ProductCatalogStatus.loaded,
            category: category,
            storeId: storeId,
            products: products,
            fetchedAt: now,
          ),
        );
      case Failure(message: final message):
        if (cached != null) {
          emit(
            ProductCatalogState(
              status: ProductCatalogStatus.loaded,
              category: category,
              storeId: storeId,
              products: cached.products,
              fetchedAt: cached.fetchedAt,
              errorMessage: message,
            ),
          );
        } else {
          emit(
            ProductCatalogState(
              status: ProductCatalogStatus.failed,
              category: category,
              storeId: storeId,
              errorMessage: message,
            ),
          );
        }
    }
  }

  _CachedCatalog? _readCache(String category, int? storeId) {
    final raw = _storageService?.getProductCatalogJson(category, storeId);
    if (raw == null) return null;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final fetchedAt = DateTime.tryParse(decoded['fetchedAt'] as String? ?? '');
      final rawItems = decoded['items'];
      if (fetchedAt == null || rawItems is! List) return null;

      final cachedStoreId = decoded['storeId'] as int?;
      if (cachedStoreId != storeId) return null; // store mismatch

      final products = rawItems
          .whereType<Map>()
          .map(
            (item) => CatalogProductModel.fromJson(
              Map<String, dynamic>.from(item),
            ).toEntity(),
          )
          .toList();
      return _CachedCatalog(fetchedAt: fetchedAt, products: products);
    } catch (_) {
      return null;
    }
  }

  bool _isFresh(DateTime fetchedAt) {
    final age = DateTime.now().difference(fetchedAt);
    return !age.isNegative && age < cacheTtl;
  }
}

class _CachedCatalog {
  final DateTime fetchedAt;
  final List<CatalogProduct> products;

  const _CachedCatalog({required this.fetchedAt, required this.products});
}
