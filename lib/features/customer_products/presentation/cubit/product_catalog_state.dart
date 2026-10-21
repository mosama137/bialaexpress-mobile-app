import 'package:equatable/equatable.dart';

import '../../domain/entities/catalog_product.dart';

enum ProductCatalogStatus { idle, loading, loaded, failed }

class ProductCatalogState extends Equatable {
  final ProductCatalogStatus status;
  final String? category;
  final List<CatalogProduct> products;
  final DateTime? fetchedAt;
  final bool isRefreshing;
  final String? errorMessage;

  const ProductCatalogState({
    this.status = ProductCatalogStatus.idle,
    this.category,
    this.products = const [],
    this.fetchedAt,
    this.isRefreshing = false,
    this.errorMessage,
  });

  @override
  List<Object?> get props => [
        status,
        category,
        products,
        fetchedAt,
        isRefreshing,
        errorMessage,
      ];
}
