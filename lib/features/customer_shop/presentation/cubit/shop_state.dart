import 'package:equatable/equatable.dart';

/// Units that only make sense as whole numbers (you can't buy 1.5 "قطعة").
const kWholeUnitOnlyUnits = {
  'كيس',
  'قطعة',
  'علبة',
  'حزمة/ربطة',
  'قفص',
  'شريط',
  'أمبول',
  'سندوتش',
  'طلب',
  'طبق',
  'طاجن',
  'وجبة',
};

const kCategoryUnits = <String, List<String>>{
  'سوبرماركت': [
    'قطعة',
    'علبة',
    'كيس',
    'زجاجة',
    'لتر',
    'كيلو',
    'جرام',
    'كرتونة',
  ],
  'خضروات': ['كيلو', 'جرام', 'قطعة', 'حزمة/ربطة', 'قفص'],
  'صيدلية': ['علبة', 'شريط', 'زجاجة', 'أمبول', 'أنبوب', 'كيس', 'بخاخة', 'قطعة'],
  'مطعم': ['وجبة', 'سندوتش', 'طلب', 'طبق', 'قطعة', 'طاجن', 'علبة', 'زجاجة'],
  'اخرى': ['قطعة', 'كيلو', 'جرام', 'لتر', 'علبة', 'كيس', 'طلب'],
};

class ShopItem extends Equatable {
  final String name;
  final double quantity;
  final String unit;

  const ShopItem({
    required this.name,
    required this.quantity,
    this.unit = 'قطعة',
  });

  /// "2" for whole numbers, "0.5" for fractions — avoids "2.0".
  String get formattedQuantity => quantity == quantity.roundToDouble()
      ? quantity.toInt().toString()
      : quantity.toString();

  Map<String, dynamic> toJson() => {
    'name': name,
    'quantity': quantity,
    'unit': unit,
  };

  factory ShopItem.fromJson(Map<String, dynamic> json) => ShopItem(
    name: json['name'] as String,
    quantity: (json['quantity'] as num).toDouble(),
    unit: json['unit'] as String? ?? 'قطعة',
  );

  @override
  List<Object?> get props => [name, quantity, unit];
}

class ShopPlace extends Equatable {
  final String name;
  final List<ShopItem> items;

  /// Collection status from the backend ("PENDING" | "IN_PROGRESS" |
  /// "COMPLETED" | "CANCELLED") — null for cart places that haven't been
  /// submitted as an order yet, where there's nothing to track.
  final String? status;

  const ShopPlace({required this.name, required this.items, this.status});

  bool get isCompleted => status == 'COMPLETED';

  Map<String, dynamic> toJson() => {
    'name': name,
    'items': items.map((item) => item.toJson()).toList(),
    'status': status,
  };

  factory ShopPlace.fromJson(Map<String, dynamic> json) => ShopPlace(
    name: (json['name'] ?? json['shopName']) as String,
    items: (json['items'] as List)
        .map((item) => ShopItem.fromJson(item as Map<String, dynamic>))
        .toList(),
    status: json['status'] as String?,
  );

  @override
  List<Object?> get props => [name, items, status];
}

sealed class ShopState extends Equatable {
  final List<ShopPlace> cart;

  const ShopState({required this.cart});

  @override
  List<Object?> get props => [cart];
}

class ShopInitial extends ShopState {
  const ShopInitial({required super.cart});
}

class ShopUpdated extends ShopState {
  const ShopUpdated({required super.cart});
}

class ShopLoading extends ShopState {
  const ShopLoading({required super.cart});
}

class ShopSuccess extends ShopState {
  const ShopSuccess({required super.cart});
}

class ShopError extends ShopState {
  final String message;

  const ShopError({required this.message, required super.cart});

  @override
  List<Object?> get props => [message, cart];
}
