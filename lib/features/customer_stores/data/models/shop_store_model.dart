class ShopStoreModel {
  final int id;
  final String category;
  final String name;

  const ShopStoreModel({
    required this.id,
    required this.category,
    required this.name,
  });

  factory ShopStoreModel.fromJson(Map<String, dynamic> json) => ShopStoreModel(
        id: json['id'] as int,
        category: json['category'] as String,
        name: json['name'] as String,
      );
}
