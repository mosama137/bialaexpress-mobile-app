class ShopStoreModel {
  final int id;
  final String category;
  final String name;
  final String? whatsappNumber;
  final bool isOpen;

  const ShopStoreModel({
    required this.id,
    required this.category,
    required this.name,
    this.whatsappNumber,
    this.isOpen = true,
  });

  factory ShopStoreModel.fromJson(Map<String, dynamic> json) => ShopStoreModel(
        id: json['id'] as int,
        category: json['category'] as String,
        name: json['name'] as String,
        whatsappNumber: json['whatsappNumber'] as String?,
        isOpen: json['isOpen'] as bool? ?? true,
      );
}
