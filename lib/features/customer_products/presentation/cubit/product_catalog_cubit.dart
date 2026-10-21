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
  int _requestGeneration = 0;

  ProductCatalogCubit(this._getProductsUseCase, this._storageService)
      : super(const ProductCatalogState());

  ProductCatalogCubit.empty() : this(null, null);

  Future<void> load(String? category, {bool forceRefresh = false}) {
    final useCase = _getProductsUseCase;
    final storage = _storageService;
    if (useCase == null || storage == null) return Future.value();

    if (category == null || category.isEmpty) {
      _requestGeneration++;
      emit(const ProductCatalogState(status: ProductCatalogStatus.loaded));
      return Future.value();
    }

    if (state.category != category) {
      _requestGeneration++;
    }

    final cached = _readCache(category);
    final currentIsFresh = state.category == category &&
        state.status == ProductCatalogStatus.loaded &&
        state.fetchedAt != null &&
        _isFresh(state.fetchedAt!);

    if (!forceRefresh && currentIsFresh) return Future.value();

    if (_inFlight != null && _inFlightCategory == category) {
      return _inFlight!;
    }

    if (cached != null) {
      final isFresh = _isFresh(cached.fetchedAt);
      emit(
        ProductCatalogState(
          status: ProductCatalogStatus.loaded,
          category: category,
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
        ),
      );
    }

    final future = _fetch(category, cached, useCase);
    _inFlight = future;
    _inFlightCategory = category;
    return future.whenComplete(() {
      if (identical(_inFlight, future)) {
        _inFlight = null;
        _inFlightCategory = null;
      }
    });
  }

  Future<void> _fetch(
    String category,
    _CachedCatalog? cached,
    GetProductsUseCase useCase,
  ) async {
    final generation = ++_requestGeneration;
    final result = await useCase(category);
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
              'items': products
                  .map(
                    (product) => {
                      'id': product.id,
                      'category': product.category,
                      'name': product.name,
                      'imgUrl': product.imgUrl,
                    },
                  )
                  .toList(),
            }),
          );
        } catch (_) {
          // A cache write failure must not hide a fresh server response.
        }
        if (isClosed || generation != _requestGeneration) return;
        emit(
          ProductCatalogState(
            status: ProductCatalogStatus.loaded,
            category: category,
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
              errorMessage: message,
            ),
          );
        }
    }
  }

  _CachedCatalog? _readCache(String category) {
    final raw = _storageService?.getProductCatalogJson(category);
    if (raw == null) return null;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final fetchedAt = DateTime.tryParse(decoded['fetchedAt'] as String? ?? '');
      final rawItems = decoded['items'];
      if (fetchedAt == null || rawItems is! List) return null;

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
