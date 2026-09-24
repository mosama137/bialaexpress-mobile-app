import 'package:equatable/equatable.dart';

enum CaptainOrderType { shopping, shipping }

class CaptainShopItem extends Equatable {
  final String itemName;
  final double quantity;
  final String unit;

  const CaptainShopItem({
    required this.itemName,
    required this.quantity,
    required this.unit,
  });

  @override
  List<Object?> get props => [itemName, quantity, unit];
}

class CaptainShopDetail extends Equatable {
  final int id;
  final int shopSequence;
  final String shopName;
  final List<CaptainShopItem> items;
  final String status;

  const CaptainShopDetail({
    required this.id,
    required this.shopSequence,
    required this.shopName,
    required this.items,
    required this.status,
  });

  @override
  List<Object?> get props => [id, shopSequence, shopName, items, status];
}

/// Full shop-by-shop breakdown for a SHOPPING order — present on the offer
/// already (`GET /captain/order`), not something fetched separately on accept.
class CaptainShoppingDetails extends Equatable {
  final int id;
  final int shopCount;
  final List<CaptainShopDetail> shops;

  const CaptainShoppingDetails({
    required this.id,
    required this.shopCount,
    required this.shops,
  });

  @override
  List<Object?> get props => [id, shopCount, shops];
}

class CaptainOrderEntity extends Equatable {
  final int id;
  final String formattedOrderId;
  final CaptainOrderType type;
  final String status; // 'PENDING' | 'IN_PROGRESS'
  final double deliveryCost;
  final double collectedPrice;
  final String? address;
  final String? from;
  final String? to;
  final String receiverPhone;
  final String receiverName;
  final String? notes;
  final DateTime createdAt;

  /// Only set for SHOPPING orders.
  final CaptainShoppingDetails? shoppingDetails;

  /// Only set for SHIPPING orders.
  final String? shippingType; // 'INTERNAL' | 'EXTERNAL'
  final String? shipmentType; // e.g. كيس / طرد / شوال
  final String? senderName;
  final String? senderPhone;
  final String? senderAddress;

  const CaptainOrderEntity({
    required this.id,
    required this.formattedOrderId,
    required this.type,
    required this.status,
    required this.deliveryCost,
    this.collectedPrice = 0,
    this.address,
    this.from,
    this.to,
    required this.receiverPhone,
    required this.receiverName,
    this.notes,
    required this.createdAt,
    this.shoppingDetails,
    this.shippingType,
    this.shipmentType,
    this.senderName,
    this.senderPhone,
    this.senderAddress,
  });

  bool get isPending => status == 'PENDING';
  bool get isInProgress => status == 'IN_PROGRESS';

  /// Pickup/route summary for display — shopping orders use `address`, shipping orders use `from`.
  String get routeFrom => from ?? address ?? 'غير محدد';

  /// Drop-off summary for display — falls back through `to`, then the
  /// receiver's name, to a friendly Arabic placeholder if both are blank.
  String get routeTo {
    if (to != null && to!.trim().isNotEmpty) return to!;
    if (receiverName.trim().isNotEmpty) return receiverName;
    return 'غير محدد';
  }

  CaptainOrderEntity copyWith({String? status}) => CaptainOrderEntity(
    id: id,
    formattedOrderId: formattedOrderId,
    type: type,
    status: status ?? this.status,
    deliveryCost: deliveryCost,
    collectedPrice: collectedPrice,
    address: address,
    from: from,
    to: to,
    receiverPhone: receiverPhone,
    receiverName: receiverName,
    notes: notes,
    createdAt: createdAt,
    shoppingDetails: shoppingDetails,
    shippingType: shippingType,
    shipmentType: shipmentType,
    senderName: senderName,
    senderPhone: senderPhone,
    senderAddress: senderAddress,
  );

  @override
  List<Object?> get props => [
    id,
    formattedOrderId,
    type,
    status,
    deliveryCost,
    collectedPrice,
    address,
    from,
    to,
    receiverPhone,
    receiverName,
    notes,
    createdAt,
    shoppingDetails,
    shippingType,
    shipmentType,
    senderName,
    senderPhone,
    senderAddress,
  ];
}
