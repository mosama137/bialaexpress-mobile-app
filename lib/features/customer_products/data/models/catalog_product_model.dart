import '../../domain/entities/catalog_product.dart';

class CatalogProductModel {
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

  const CatalogProductModel({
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

  factory CatalogProductModel.fromJson(Map<String, dynamic> json) =>
      CatalogProductModel(
        id: (json['id'] as num).toInt(),
        category: json['category'] as String,
        subcategoryId: json['subcategoryId'] as int?,
        subcategoryName: json['subcategoryName'] as String?,
        storeId: json['storeId'] as int?,
        storeName: json['storeName'] as String?,
        name: json['name'] as String,
        imgUrl: json['imgUrl'] as String? ?? '',
        price: json['price']?.toString(),
        compareAtPrice: json['compareAtPrice']?.toString(),
        offerPrice: json['offerPrice']?.toString(),
        offerExpiresAt: json['offerExpiresAt'] != null
            ? DateTime.tryParse(json['offerExpiresAt'].toString())
            : null,
        isOfferActive: json['isOfferActive'] as bool? ?? false,
      );

  CatalogProduct toEntity() => CatalogProduct(
        id: id,
        category: category,
        subcategoryId: subcategoryId,
        subcategoryName: subcategoryName,
        storeId: storeId,
        storeName: storeName,
        name: name,
        imgUrl: imgUrl,
        price: price,
        compareAtPrice: compareAtPrice,
        offerPrice: offerPrice,
        offerExpiresAt: offerExpiresAt,
        isOfferActive: isOfferActive,
      );
}
