import 'package:equatable/equatable.dart';
import '../../domain/entities/shop_store.dart';

enum ShopStoresStatus { loading, loaded, failed }

class ShopStoresState extends Equatable {
  final ShopStoresStatus status;
  final List<ShopStore> stores;
  final String? errorMessage;

  const ShopStoresState._(this.status, this.stores, [this.errorMessage]);

  const ShopStoresState.loading() : this._(ShopStoresStatus.loading, const []);

  const ShopStoresState.loaded(List<ShopStore> stores)
      : this._(ShopStoresStatus.loaded, stores);

  const ShopStoresState.failed([String? errorMessage])
      : this._(ShopStoresStatus.failed, const [], errorMessage);

  /// Store names for a backend category key, in API order. Empty while
  /// loading, after a failure or for a null key — callers treat "no names"
  /// as "hide the store picker and keep the legacy behavior".
  List<String> namesFor(String? apiCategory) {
    if (status != ShopStoresStatus.loaded || apiCategory == null) {
      return const [];
    }
    return stores
        .where((store) => store.category == apiCategory)
        .map((store) => store.name)
        .toList();
  }

  /// All store objects for a backend category key.
  List<ShopStore> storesFor(String? apiCategory) {
    if (status != ShopStoresStatus.loaded || apiCategory == null) {
      return const [];
    }
    return stores.where((store) => store.category == apiCategory).toList();
  }

  /// Returns whether the store matching [storeName] (and optional [apiCategory])
  /// is currently open. Unknown stores default to open so legacy flows and the
  /// captain list (which has no open flag) are never blocked.
  bool isOpenFor(String? apiCategory, String storeName) {
    if (status != ShopStoresStatus.loaded) return true;
    final trimmed = storeName.trim();
    for (final store in stores) {
      if (apiCategory != null && store.category != apiCategory) continue;
      if (store.name.trim() == trimmed) return store.isOpen;
    }
    return true;
  }

  /// Returns the ID of a store matching the given category and name.
  int? storeIdFor(String? apiCategory, String? storeName) {
    if (status != ShopStoresStatus.loaded || apiCategory == null || storeName == null) {
      return null;
    }
    for (final store in stores) {
      if (store.category == apiCategory && store.name == storeName) {
        return store.id;
      }
    }
    return null;
  }

  /// Returns the WhatsApp number for a store matching the given store name
  /// (optionally matching category if provided).
  String? whatsappFor(String storeName, {String? apiCategory}) {
    if (status != ShopStoresStatus.loaded) return null;
    final trimmed = storeName.trim();
    for (final store in stores) {
      if (apiCategory != null && store.category != apiCategory) continue;
      if (store.name.trim() == trimmed) {
        final phone = store.whatsappNumber?.trim();
        if (phone != null && phone.isNotEmpty) return phone;
      }
    }
    return null;
  }

  @override
  List<Object?> get props => [status, stores, errorMessage];
}
