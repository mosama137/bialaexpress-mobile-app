import 'package:equatable/equatable.dart';

class CatalogProduct extends Equatable {
  final int id;
  final String category;
  final String name;
  final String imgUrl;

  const CatalogProduct({
    required this.id,
    required this.category,
    required this.name,
    required this.imgUrl,
  });

  @override
  List<Object?> get props => [id, category, name, imgUrl];
}
