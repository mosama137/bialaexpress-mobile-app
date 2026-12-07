import 'package:equatable/equatable.dart';

class StoreOrderCaptain extends Equatable {
  final String name;
  final String phone;

  const StoreOrderCaptain({required this.name, required this.phone});

  factory StoreOrderCaptain.fromJson(Map<String, dynamic> json) =>
      StoreOrderCaptain(
        name: json['name']?.toString() ?? '',
        phone: json['phone']?.toString() ?? '',
      );

  @override
  List<Object?> get props => [name, phone];
}

class StoreOrderItem extends Equatable {
  final String itemName;
  final double quantity;
  final String unit;
  final String? imgUrl;
  final String? price;
  final String? compareAtPrice;
  final int? productId;

  const StoreOrderItem({
    required this.itemName,
    required this.quantity,
    required this.unit,
    this.imgUrl,
    this.price,
    this.compareAtPrice,
    this.productId,
  });

  String get formattedQuantity => quantity == quantity.roundToDouble()
      ? quantity.toInt().toString()
      : quantity.toString();

  factory StoreOrderItem.fromJson(Map<String, dynamic> json) => StoreOrderItem(
    itemName: (json['itemName'] ?? json['name'] ?? '').toString(),
    quantity: double.tryParse('${json['quantity'] ?? 1}') ?? 1,
    unit: json['unit']?.toString() ?? 'قطعة',
    imgUrl: json['imgUrl']?.toString(),
    price: json['price']?.toString(),
    compareAtPrice: json['compareAtPrice']?.toString(),
    productId: (json['productId'] as num?)?.toInt(),
  );

  @override
  List<Object?> get props => [
    itemName,
    quantity,
    unit,
    imgUrl,
    price,
    compareAtPrice,
    productId,
  ];
}

class StoreOrderModel extends Equatable {
  final int shopOrderId;
  final int orderId;
  final String formattedOrderId;
  final int shopSequence;
  final String shopName;
  final List<StoreOrderItem> items;
  final String orderStatus;
  final String shopStatus;
  final DateTime? preparedAt;
  final String? paidAmount;
  final StoreOrderCaptain? captain;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  const StoreOrderModel({
    required this.shopOrderId,
    required this.orderId,
    required this.formattedOrderId,
    required this.shopSequence,
    required this.shopName,
    required this.items,
    required this.orderStatus,
    required this.shopStatus,
    this.preparedAt,
    this.paidAmount,
    this.captain,
    this.createdAt,
    this.updatedAt,
  });

  bool get isPrepared => preparedAt != null;
  bool get isPickedUp => shopStatus == 'COMPLETED';
  bool get isCancelled =>
      orderStatus == 'CANCELLED' || shopStatus == 'CANCELLED';
  bool get isCompleted => orderStatus == 'COMPLETED';
  bool get isActiveOrder =>
      orderStatus == 'PENDING' || orderStatus == 'IN_PROGRESS';
  bool get canMarkPrepared =>
      isActiveOrder &&
      !isPrepared &&
      shopStatus != 'COMPLETED' &&
      shopStatus != 'CANCELLED';

  int get totalItemsCount => items.length;

  double? get estimatedItemsSubtotal {
    if (items.isEmpty) return null;
    double sum = 0;
    var hasAnyPrice = false;
    for (final item in items) {
      final p = double.tryParse(item.price?.trim() ?? '');
      if (p != null && p > 0) {
        sum += p * item.quantity;
        hasAnyPrice = true;
      }
    }
    return hasAnyPrice ? sum : null;
  }

  factory StoreOrderModel.fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    final items = rawItems is List
        ? rawItems
              .whereType<Map<String, dynamic>>()
              .map(StoreOrderItem.fromJson)
              .toList()
        : const <StoreOrderItem>[];
    final rawCaptain = json['captain'];
    final captain = rawCaptain is Map<String, dynamic>
        ? StoreOrderCaptain.fromJson(rawCaptain)
        : null;
    return StoreOrderModel(
      shopOrderId: (json['shopOrderId'] as num?)?.toInt() ?? 0,
      orderId: (json['orderId'] as num?)?.toInt() ?? 0,
      formattedOrderId: json['formattedOrderId']?.toString() ?? '',
      shopSequence: (json['shopSequence'] as num?)?.toInt() ?? 1,
      shopName: json['shopName']?.toString() ?? '',
      items: items,
      orderStatus: json['orderStatus']?.toString() ?? 'PENDING',
      shopStatus: json['shopStatus']?.toString() ?? 'PENDING',
      preparedAt: json['preparedAt'] != null
          ? DateTime.tryParse(json['preparedAt'].toString())?.toLocal()
          : null,
      paidAmount: json['paidAmount']?.toString(),
      captain: captain,
      createdAt: json['createdAt'] != null
          ? DateTime.tryParse(json['createdAt'].toString())?.toLocal()
          : null,
      updatedAt: json['updatedAt'] != null
          ? DateTime.tryParse(json['updatedAt'].toString())?.toLocal()
          : null,
    );
  }

  StoreOrderModel copyWith({DateTime? preparedAt}) => StoreOrderModel(
    shopOrderId: shopOrderId,
    orderId: orderId,
    formattedOrderId: formattedOrderId,
    shopSequence: shopSequence,
    shopName: shopName,
    items: items,
    orderStatus: orderStatus,
    shopStatus: shopStatus,
    preparedAt: preparedAt ?? this.preparedAt,
    paidAmount: paidAmount,
    captain: captain,
    createdAt: createdAt,
    updatedAt: updatedAt,
  );

  @override
  List<Object?> get props => [
    shopOrderId,
    orderId,
    formattedOrderId,
    shopSequence,
    shopName,
    items,
    orderStatus,
    shopStatus,
    preparedAt,
    paidAmount,
    captain,
    createdAt,
    updatedAt,
  ];
}

class StoreSubcategoryModel extends Equatable {
  final int id;
  final String category;
  final String name;
  final bool isActive;

  const StoreSubcategoryModel({
    required this.id,
    required this.category,
    required this.name,
    this.isActive = true,
  });

  factory StoreSubcategoryModel.fromJson(Map<String, dynamic> json) =>
      StoreSubcategoryModel(
        id: (json['id'] as num?)?.toInt() ?? 0,
        category: json['category']?.toString() ?? '',
        name: json['name']?.toString() ?? '',
        isActive: json['isActive'] as bool? ?? true,
      );

  @override
  List<Object?> get props => [id, category, name, isActive];
}

class StoreProductModel extends Equatable {
  final int id;
  final String category;
  final int? subcategoryId;
  final String? subcategoryName;
  final int? storeId;
  final String name;
  final String? imgUrl;
  final String? price;
  final String? compareAtPrice;
  final String? offerPrice;
  final DateTime? offerExpiresAt;
  final bool isActive;

  const StoreProductModel({
    required this.id,
    required this.category,
    this.subcategoryId,
    this.subcategoryName,
    this.storeId,
    required this.name,
    this.imgUrl,
    this.price,
    this.compareAtPrice,
    this.offerPrice,
    this.offerExpiresAt,
    this.isActive = true,
  });

  double? get priceValue => double.tryParse(price?.trim() ?? '');
  double? get compareAtPriceValue =>
      double.tryParse(compareAtPrice?.trim() ?? '');
  double? get offerPriceValue => double.tryParse(offerPrice?.trim() ?? '');

  bool get hasValidPrice => (priceValue ?? 0) > 0;

  bool get hasActiveOffer {
    if (offerPrice == null || offerPrice!.trim().isEmpty) return false;
    if (offerExpiresAt != null && offerExpiresAt!.isBefore(DateTime.now())) {
      return false;
    }
    return (offerPriceValue ?? 0) > 0;
  }

  /// Discount percentage (1..99) for active offer relative to base/compare price.
  int? get discountPercent {
    if (!hasActiveOffer) return null;
    final offer = offerPriceValue;
    final base = priceValue ?? compareAtPriceValue;
    if (offer == null || base == null || base <= 0 || offer >= base) {
      return null;
    }
    final pct = (((base - offer) / base) * 100).round();
    if (pct <= 0) return null;
    return pct.clamp(1, 99);
  }

  /// Monetary savings for active offer.
  double? get savingsAmount {
    if (!hasActiveOffer) return null;
    final offer = offerPriceValue;
    final base = priceValue;
    if (offer == null || base == null || base <= offer) return null;
    return base - offer;
  }

  /// True when an active offer expires within the next 48 hours.
  bool get isOfferExpiringSoon {
    if (!hasActiveOffer || offerExpiresAt == null) return false;
    final diff = offerExpiresAt!.difference(DateTime.now());
    return !diff.isNegative && diff.inHours <= 48;
  }

  factory StoreProductModel.fromJson(Map<String, dynamic> json) =>
      StoreProductModel(
        id: (json['id'] as num?)?.toInt() ?? 0,
        category: json['category']?.toString() ?? '',
        subcategoryId: (json['subcategoryId'] as num?)?.toInt(),
        subcategoryName: json['subcategoryName']?.toString(),
        storeId: (json['storeId'] as num?)?.toInt(),
        name: json['name']?.toString() ?? '',
        imgUrl: json['imgUrl']?.toString(),
        price: json['price']?.toString(),
        compareAtPrice: json['compareAtPrice']?.toString(),
        offerPrice: json['offerPrice']?.toString(),
        offerExpiresAt: json['offerExpiresAt'] != null
            ? DateTime.tryParse(json['offerExpiresAt'].toString())?.toLocal()
            : null,
        isActive: json['isActive'] as bool? ?? true,
      );

  StoreProductModel copyWith({bool? isActive}) => StoreProductModel(
    id: id,
    category: category,
    subcategoryId: subcategoryId,
    subcategoryName: subcategoryName,
    storeId: storeId,
    name: name,
    imgUrl: imgUrl,
    price: price,
    compareAtPrice: compareAtPrice,
    offerPrice: offerPrice,
    offerExpiresAt: offerExpiresAt,
    isActive: isActive ?? this.isActive,
  );

  @override
  List<Object?> get props => [
    id,
    category,
    subcategoryId,
    subcategoryName,
    storeId,
    name,
    imgUrl,
    price,
    compareAtPrice,
    offerPrice,
    offerExpiresAt,
    isActive,
  ];
}
