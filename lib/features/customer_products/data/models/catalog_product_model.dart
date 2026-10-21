import '../../domain/entities/catalog_product.dart';

class CatalogProductModel {
  final int id;
  final String category;
  final String name;
  final String imgUrl;

  const CatalogProductModel({
    required this.id,
    required this.category,
    required this.name,
    required this.imgUrl,
  });

  factory CatalogProductModel.fromJson(Map<String, dynamic> json) =>
      CatalogProductModel(
        id: (json['id'] as num).toInt(),
        category: json['category'] as String,
        name: json['name'] as String,
        imgUrl: json['imgUrl'] as String? ?? '',
      );

  CatalogProduct toEntity() => CatalogProduct(
        id: id,
        category: category,
        name: name,
        imgUrl: imgUrl,
      );
}
