import 'package:equatable/equatable.dart';
import '../../domain/entities/shop_store.dart';

enum ShopStoresStatus { loading, loaded, failed }

class ShopStoresState extends Equatable {
  final ShopStoresStatus status;
  final List<ShopStore> stores;

  const ShopStoresState._(this.status, this.stores);

  const ShopStoresState.loading() : this._(ShopStoresStatus.loading, const []);

  const ShopStoresState.loaded(List<ShopStore> stores)
      : this._(ShopStoresStatus.loaded, stores);

  const ShopStoresState.failed() : this._(ShopStoresStatus.failed, const []);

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

  @override
  List<Object?> get props => [status, stores];
}
