import 'dart:async';
import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/result.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/utils/retry_scheduler.dart';
import '../../data/models/catalog_product_model.dart';
import '../../domain/entities/catalog_product.dart';
import '../../domain/usecases/get_products_usecase.dart';
import 'product_catalog_state.dart';

class ProductCatalogCubit extends Cubit<ProductCatalogState> {
  static const Duration defaultFreshTtl = Duration(minutes: 2);
  static const int _maxMemoryEntries = 10;
  static final Expando<Map<String, _CachedCatalog>> _memoryCacheByStorage =
      Expando<Map<String, _CachedCatalog>>('product_catalog_memory_cache');

  final GetProductsUseCase? _getProductsUseCase;
  final StorageService? _storageService;
  final Duration _freshTtl;
  final DateTime Function() _now;
  final RetryScheduler _retryScheduler = RetryScheduler(maxAttempts: 3);
  Future<void>? _inFlight;
  String? _inFlightCategory;
  int? _inFlightStoreId;
  int _requestGeneration = 0;

  ProductCatalogCubit(
    this._getProductsUseCase,
    this._storageService, {
    Duration freshTtl = defaultFreshTtl,
    DateTime Function()? now,
  }) : _freshTtl = freshTtl,
       _now = now ?? DateTime.now,
       super(const ProductCatalogState()) {
    addSessionInvalidationListener(_storageService, _clearMemoryCache);
  }

  ProductCatalogCubit.empty() : this(null, null);

  static String _memoryKey(String category, int? storeId) =>
      storeId != null ? '${category}_$storeId' : category;

  Map<String, _CachedCatalog>? _memoryMap() {
    final storage = _storageService;
    if (storage == null) return null;
    return _memoryCacheByStorage[storage] ??= <String, _CachedCatalog>{};
  }

  void _clearMemoryCache() {
    _memoryMap()?.clear();
  }

  void _writeMemoryCache(String category, int? storeId, _CachedCatalog entry) {
    final map = _memoryMap();
    if (map == null) return;
    final key = _memoryKey(category, storeId);
    map.remove(key);
    map[key] = entry;
    while (map.length > _maxMemoryEntries) {
      map.remove(map.keys.first);
    }
  }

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
    if (isDifferentCategory || isDifferentStore || forceRefresh) {
      if (isDifferentCategory || isDifferentStore) {
        _requestGeneration++;
      }
      _retryScheduler.reset();
    } else {
      _retryScheduler.cancel();
    }

    final cached = _readCache(category, storeId);
    final now = _now();

    if (!forceRefresh &&
        cached != null &&
        !cached.fetchedAt.isAfter(now) &&
        now.difference(cached.fetchedAt) < _freshTtl) {
      emit(
        ProductCatalogState(
          status: ProductCatalogStatus.loaded,
          category: category,
          storeId: storeId,
          products: cached.products,
          fetchedAt: cached.fetchedAt,
          isRefreshing: false,
        ),
      );
      return Future.value();
    }

    if (_inFlight != null && _inFlightCategory == category && _inFlightStoreId == storeId) {
      return _inFlight!;
    }

    if (cached != null) {
      emit(
        ProductCatalogState(
          status: ProductCatalogStatus.loaded,
          category: category,
          storeId: storeId,
          products: cached.products,
          fetchedAt: cached.fetchedAt,
          isRefreshing: true,
        ),
      );
    } else {
      emit(
        ProductCatalogState(
          status: ProductCatalogStatus.loading,
          category: category,
          storeId: storeId,
        ),
      );
    }

    final future = _fetch(category, storeId, cached, useCase, forceRefresh: forceRefresh);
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
    GetProductsUseCase useCase, {
    bool forceRefresh = false,
  }) async {
    final generation = ++_requestGeneration;
    final cacheIdToSend = forceRefresh ? null : cached?.cacheId;
    final result = await useCase(category, storeId: storeId, cacheId: cacheIdToSend);
    if (isClosed || generation != _requestGeneration) return;

    switch (result) {
      case Success(data: final batch):
        final now = _now();

        if (batch.isNotModified && cached != null) {
          final updatedCacheId = batch.cacheId ?? cached.cacheId;
          _writeMemoryCache(
            category,
            storeId,
            _CachedCatalog(
              fetchedAt: now,
              cacheId: updatedCacheId,
              products: cached.products,
            ),
          );
          await _persistCatalogToDisk(
            category: category,
            storeId: storeId,
            cacheId: updatedCacheId,
            fetchedAt: now,
            products: cached.products,
          );
          if (isClosed || generation != _requestGeneration) return;
          emit(
            ProductCatalogState(
              status: ProductCatalogStatus.loaded,
              category: category,
              storeId: storeId,
              products: cached.products,
              fetchedAt: now,
              isRefreshing: false,
            ),
          );
          return;
        }

        final products = batch.products;
        _writeMemoryCache(
          category,
          storeId,
          _CachedCatalog(
            fetchedAt: now,
            cacheId: batch.cacheId,
            products: products,
          ),
        );
        await _persistCatalogToDisk(
          category: category,
          storeId: storeId,
          cacheId: batch.cacheId,
          fetchedAt: now,
          products: products,
        );
        if (isClosed || generation != _requestGeneration) return;
        _retryScheduler.reset();
        emit(
          ProductCatalogState(
            status: ProductCatalogStatus.loaded,
            category: category,
            storeId: storeId,
            products: products,
            fetchedAt: now,
            isRefreshing: false,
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
              isRefreshing: false,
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
          _retryScheduler.schedule(() {
            if (!isClosed && generation == _requestGeneration) {
              load(category, storeId: storeId, forceRefresh: false);
            }
          });
        }
    }
  }

  @override
  Future<void> close() {
    removeSessionInvalidationListener(_storageService, _clearMemoryCache);
    _retryScheduler.dispose();
    return super.close();
  }

  Future<void> _persistCatalogToDisk({
    required String category,
    required int? storeId,
    required String? cacheId,
    required DateTime fetchedAt,
    required List<CatalogProduct> products,
  }) async {
    final storage = _storageService;
    if (storage == null) return;
    try {
      await storage.saveProductCatalogJson(
        category,
        jsonEncode({
          'version': 2,
          'cacheId': cacheId,
          'fetchedAt': fetchedAt.toIso8601String(),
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
  }

  _CachedCatalog? _readCache(String category, int? storeId) {
    final memKey = _memoryKey(category, storeId);
    final inMemory = _memoryMap()?[memKey];
    if (inMemory != null) return inMemory;

    final raw = _storageService?.getProductCatalogJson(category, storeId);
    if (raw == null) return null;

    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return null;
      final fetchedAt = DateTime.tryParse(decoded['fetchedAt'] as String? ?? '');
      final cacheId = decoded['cacheId'] as String?;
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
      final entry = _CachedCatalog(
        fetchedAt: fetchedAt,
        cacheId: cacheId,
        products: products,
      );
      _writeMemoryCache(category, storeId, entry);
      return entry;
    } catch (_) {
      return null;
    }
  }
}

class _CachedCatalog {
  final DateTime fetchedAt;
  final String? cacheId;
  final List<CatalogProduct> products;

  const _CachedCatalog({required this.fetchedAt, this.cacheId, required this.products});
}
