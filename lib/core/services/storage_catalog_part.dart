part of 'storage_service.dart';

/// Bounded catalog LRU, pricing, offers, and store-list cache helpers for
/// [StorageService].
mixin _StorageCatalogCacheMixin on ChangeNotifier {
  SharedPreferences get _prefs;

  static const String _productCatalogPrefix = 'product_catalog_v1_';
  static const String _productCatalogLruKey = 'product_catalog_lru_v1';
  static const String _homeOffersCacheKey = 'home_offers_cache_v1';
  static const String _shopStoresCacheKey = 'shop_stores_cache_v1';
  static const String _clientPricingCacheKey = 'client_pricing_cache_v1';

  static String _catalogKey(String category, [int? storeId]) => storeId != null
      ? '$_productCatalogPrefix${category}_$storeId'
      : '$_productCatalogPrefix$category';

  String? getProductCatalogJson(String category, [int? storeId]) =>
      _prefs.getString(_catalogKey(category, storeId));

  Future<void> saveProductCatalogJson(
    String category,
    String json, [
    int? storeId,
  ]) async {
    final key = _catalogKey(category, storeId);
    await _prefs.setString(key, json);

    // Maintain a bounded LRU index so SharedPreferences does not grow without
    // limit as users browse many stores over time.
    final lru = List<String>.from(
      _prefs.getStringList(_productCatalogLruKey) ?? const [],
    );
    lru.remove(key);
    lru.insert(0, key);

    // Pick up any legacy keys written before LRU tracking existed so they are
    // also bounded under maxCachedCatalogs.
    final allCatalogKeys = _prefs
        .getKeys()
        .where((k) => k.startsWith(_productCatalogPrefix))
        .toSet();
    lru.removeWhere((k) => !allCatalogKeys.contains(k));
    for (final k in allCatalogKeys) {
      if (!lru.contains(k)) lru.add(k);
    }

    final evictions = <Future<bool>>[];
    if (lru.length > StorageService.maxCachedCatalogs) {
      final overflow = lru.sublist(StorageService.maxCachedCatalogs);
      lru.removeRange(StorageService.maxCachedCatalogs, lru.length);
      for (final oldKey in overflow) {
        evictions.add(_prefs.remove(oldKey));
      }
    }
    evictions.add(_prefs.setStringList(_productCatalogLruKey, lru));
    await Future.wait(evictions);
  }

  Future<void> clearProductCatalog(String category, [int? storeId]) async {
    final key = _catalogKey(category, storeId);
    final lru = List<String>.from(
      _prefs.getStringList(_productCatalogLruKey) ?? const [],
    )..remove(key);
    await Future.wait([
      _prefs.remove(key),
      _prefs.setStringList(_productCatalogLruKey, lru),
    ]);
  }

  String? getClientPricingJson() => _prefs.getString(_clientPricingCacheKey);

  Future<void> saveClientPricingJson(String json) async {
    await _prefs.setString(_clientPricingCacheKey, json);
  }

  Future<void> clearClientPricingCache() async {
    await _prefs.remove(_clientPricingCacheKey);
  }

  String? getHomeOffersJson() => _prefs.getString(_homeOffersCacheKey);

  Future<void> saveHomeOffersJson(String json) async {
    await _prefs.setString(_homeOffersCacheKey, json);
  }

  Future<void> clearHomeOffersCache() async {
    await _prefs.remove(_homeOffersCacheKey);
  }

  String? getShopStoresJson() => _prefs.getString(_shopStoresCacheKey);

  Future<void> saveShopStoresJson(String json) async {
    await _prefs.setString(_shopStoresCacheKey, json);
  }

  Future<void> clearShopStoresCache() async {
    await _prefs.remove(_shopStoresCacheKey);
  }
}
