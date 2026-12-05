import 'package:equatable/equatable.dart';

class StoreSummary extends Equatable {
  final int id;
  final String name;
  final String category;
  final String? imgUrl;
  final bool isActive;
  final bool isClosedNow;
  final String? openTime;
  final String? closeTime;

  const StoreSummary({
    required this.id,
    required this.name,
    required this.category,
    this.imgUrl,
    this.isActive = true,
    this.isClosedNow = false,
    this.openTime,
    this.closeTime,
  });

  factory StoreSummary.fromJson(Map<String, dynamic> json) {
    return StoreSummary(
      id: (json['id'] as num?)?.toInt() ?? 0,
      name: json['name']?.toString() ?? '',
      category: json['category']?.toString() ?? 'OTHER',
      imgUrl: json['imgUrl']?.toString(),
      isActive: json['isActive'] as bool? ?? true,
      isClosedNow: json['isClosedNow'] as bool? ?? false,
      openTime: json['openTime']?.toString(),
      closeTime: json['closeTime']?.toString(),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'name': name,
    'category': category,
    'imgUrl': imgUrl,
    'isActive': isActive,
    'isClosedNow': isClosedNow,
    'openTime': openTime,
    'closeTime': closeTime,
  };

  String get categoryArabicLabel => switch (category) {
    'SUPERMARKET' => 'سوبرماركت',
    'RESTAURANT' => 'مطاعم',
    'PHARMACY' => 'صيدلية',
    'VEGETABLES' => 'خضار وفاكهة',
    'NUTS' => 'تسالي ومشروبات',
    'BAKERY' => 'مخبوزات',
    'DAIRY' => 'ألبان ومنتجاتها',
    'CARE' => 'عناية شخصية',
    _ => 'محلات أخرى',
  };

  @override
  List<Object?> get props => [
    id,
    name,
    category,
    imgUrl,
    isActive,
    isClosedNow,
    openTime,
    closeTime,
  ];
}
