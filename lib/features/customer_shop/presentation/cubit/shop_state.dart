import 'package:equatable/equatable.dart';

/// Units that only make sense as whole numbers (you can't buy 1.5 "قطعة").
const kWholeUnitOnlyUnits = {
  'كيس',
  'قطعة',
  'علبة',
  'حزمة/ربطة',
  'قفص',
  'رغيف',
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
  'خضار وفاكهة': ['كيلو', 'جرام', 'قطعة', 'حزمة/ربطة', 'قفص'],
  'صيدلية': ['علبة', 'شريط', 'زجاجة', 'أمبول', 'أنبوب', 'كيس', 'بخاخة', 'قطعة'],
  'مطعم': ['وجبة', 'سندوتش', 'طلب', 'طبق', 'قطعة', 'طاجن', 'علبة', 'زجاجة'],
  'مطاعم': ['وجبة', 'سندوتش', 'طلب', 'طبق', 'قطعة', 'طاجن', 'علبة', 'زجاجة'],
  'تسالي ومشروبات': ['كيس', 'علبة', 'قطعة', 'كيلو', 'جرام', 'زجاجة', 'لتر'],
  'مخبوزات': ['رغيف', 'قطعة', 'كيس', 'علبة', 'كيلو', 'جرام', 'حزمة/ربطة'],
  'ألبان ومنتجاتها': ['لتر', 'كيلو', 'جرام', 'قطعة', 'علبة', 'زجاجة', 'كيس'],
  'عناية شخصية': ['قطعة', 'علبة', 'زجاجة', 'أنبوب', 'كيس', 'بخاخة'],
  'محلات اخرى': ['قطعة', 'كيلو', 'جرام', 'لتر', 'علبة', 'كيس', 'طلب'],
};

const String kPrescriptionItemName = 'شراء الأدوية حسب الروشتة';
const String kPrescriptionItemUnit = 'طلب';

class ShopItem extends Equatable {
  final String name;
  final double quantity;
  final String unit;
  final String? imgUrl;
  final String? price;
  final String? compareAtPrice;
  final int? productId;

  const ShopItem({
    required this.name,
    required this.quantity,
    this.unit = 'قطعة',
    this.imgUrl,
    this.price,
    this.compareAtPrice,
    this.productId,
  });

  bool get isPrescription =>
      name == kPrescriptionItemName ||
      (imgUrl?.contains('/temp-prescriptions/') ?? false);

  /// "2" for whole numbers, "0.5" for fractions — avoids "2.0".
  String get formattedQuantity => quantity == quantity.roundToDouble()
      ? quantity.toInt().toString()
      : quantity.toString();

  double? get subtotal {
    if (price == null || price!.isEmpty) return null;
    final unitPrice = double.tryParse(price!);
    if (unitPrice == null) return null;
    return unitPrice * quantity;
  }

  Map<String, dynamic> toJson() => {
    'name': name,
    'quantity': quantity,
    'unit': unit,
    'imgUrl': imgUrl,
    if (price != null) 'price': price,
    if (compareAtPrice != null) 'compareAtPrice': compareAtPrice,
    if (productId != null) 'productId': productId,
  };

  factory ShopItem.fromJson(Map<String, dynamic> json) => ShopItem(
    name: json['name'] as String,
    quantity: (json['quantity'] as num).toDouble(),
    unit: json['unit'] as String? ?? 'قطعة',
    imgUrl: json['imgUrl'] as String?,
    price: json['price']?.toString(),
    compareAtPrice: json['compareAtPrice']?.toString(),
    productId: json['productId'] as int?,
  );

  ShopItem copyWith({
    String? name,
    double? quantity,
    String? unit,
    String? imgUrl,
    String? price,
    String? compareAtPrice,
    int? productId,
  }) {
    return ShopItem(
      name: name ?? this.name,
      quantity: quantity ?? this.quantity,
      unit: unit ?? this.unit,
      imgUrl: imgUrl ?? this.imgUrl,
      price: price ?? this.price,
      compareAtPrice: compareAtPrice ?? this.compareAtPrice,
      productId: productId ?? this.productId,
    );
  }

  @override
  List<Object?> get props => [name, quantity, unit, imgUrl, price, compareAtPrice, productId];
}

class ShopPlace extends Equatable {
  final String name;
  final List<ShopItem> items;

  /// Collection status from the backend ("PENDING" | "IN_PROGRESS" |
  /// "COMPLETED" | "CANCELLED") — null for cart places that haven't been
  /// submitted as an order yet, where there's nothing to track.
  final String? status;

  /// Title of the category this place was created under ('سوبرماركت',
  /// 'صيدلية', ...). Null for legacy places saved before store names existed
  /// and for custom `محلات اخرى` places — callers then fall back to matching
  /// [name] against the category titles. Never sent to the backend.
  final String? category;

  /// Captain-entered purchase total for this shop, as returned by the order
  /// details API. Null for carts and orders completed without an amount.
  final String? paidAmount;

  /// Optional backend store ID when selected from the managed stores directory.
  final int? storeId;

  const ShopPlace({
    required this.name,
    required this.items,
    this.status,
    this.category,
    this.paidAmount,
    this.storeId,
  });

  bool get isCompleted => status == 'COMPLETED';

  double get estimatedGoodsTotal {
    double sum = 0.0;
    for (final item in items) {
      final sub = item.subtotal;
      if (sub != null) sum += sub;
    }
    return sum;
  }

  bool get hasCompletePrices =>
      items.isNotEmpty && items.every((item) => item.subtotal != null);

  bool get hasAnyPricedItems => items.any((item) => item.subtotal != null);

  Map<String, dynamic> toJson() => {
    'name': name,
    'items': items.map((item) => item.toJson()).toList(),
    'status': status,
    'category': category,
    'paidAmount': paidAmount,
    if (storeId != null) 'storeId': storeId,
  };

  factory ShopPlace.fromJson(Map<String, dynamic> json) => ShopPlace(
    name: (json['name'] ?? json['shopName']) as String,
    items: (json['items'] as List)
        .map((item) => ShopItem.fromJson(item as Map<String, dynamic>))
        .toList(),
    status: json['status'] as String?,
    category: json['category'] as String?,
    paidAmount: json['paidAmount']?.toString(),
    storeId: (json['storeId'] as num?)?.toInt(),
  );

  @override
  List<Object?> get props => [name, items, status, category, paidAmount, storeId];
}

sealed class ShopState extends Equatable {
  final List<ShopPlace> cart;

  const ShopState({required this.cart});

  double get totalEstimatedGoods =>
      cart.fold(0.0, (acc, p) => acc + p.estimatedGoodsTotal);

  bool get hasAnyPricedItems =>
      cart.any((p) => p.hasAnyPricedItems);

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
