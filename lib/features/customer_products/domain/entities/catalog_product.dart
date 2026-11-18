import 'package:equatable/equatable.dart';

class CatalogProduct extends Equatable {
  final int id;
  final String category;
  final int? subcategoryId;
  final String? subcategoryName;
  final int? storeId;
  final String? storeName;
  final String name;
  final String imgUrl;
  final String? price;
  final String? compareAtPrice;
  final String? offerPrice;
  final DateTime? offerExpiresAt;
  final bool isOfferActive;

  const CatalogProduct({
    required this.id,
    required this.category,
    this.subcategoryId,
    this.subcategoryName,
    this.storeId,
    this.storeName,
    required this.name,
    required this.imgUrl,
    this.price,
    this.compareAtPrice,
    this.offerPrice,
    this.offerExpiresAt,
    this.isOfferActive = false,
  });

  bool get hasOffer =>
      isOfferActive && offerPrice != null && offerPrice!.isNotEmpty;

  String? get effectivePrice => hasOffer ? offerPrice : price;

  @override
  List<Object?> get props => [
        id,
        category,
        subcategoryId,
        subcategoryName,
        storeId,
        storeName,
        name,
        imgUrl,
        price,
        compareAtPrice,
        offerPrice,
        offerExpiresAt,
        isOfferActive,
      ];
}

class CatalogProductBatch extends Equatable {
  final bool isNotModified;
  final String? cacheId;
  final List<CatalogProduct> products;

  const CatalogProductBatch({
    this.isNotModified = false,
    this.cacheId,
    this.products = const [],
  });

  @override
  List<Object?> get props => [isNotModified, cacheId, products];
}
