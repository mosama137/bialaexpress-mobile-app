class AdModel {
  final int id;
  final String imgUrl;
  final bool isActive;

  const AdModel({required this.id, required this.imgUrl, required this.isActive});

  factory AdModel.fromJson(Map<String, dynamic> json) => AdModel(
        id: json['id'] as int,
        imgUrl: json['imgUrl'] as String,
        isActive: json['isActive'] as bool,
      );
}
