import '../../../customer_shop/presentation/cubit/shop_state.dart' show ShopItem, ShopPlace;
import '../../domain/entities/remote_order_summary.dart';
import '../../../../core/models/internal_shipment.dart';
import '../../../../core/models/shipment_workflow.dart';

/// Parses the `shops` breakdown as returned inline on `GET /order/client`
/// (`shopName`/`itemName` wire keys) into the app's internal `ShopPlace`
/// shape (`name`) — same shape the cart already uses locally.
List<ShopPlace> _parseShops(dynamic rawShops) {
  if (rawShops is! List) return const [];
  return rawShops.whereType<Map<String, dynamic>>().map((shop) {
    final rawItems = shop['items'];
    return ShopPlace(
      name: shop['shopName'] as String? ?? '',
      status: shop['status'] as String?,
      paidAmount: shop['paidAmount']?.toString(),
      storeId: (shop['storeId'] as num?)?.toInt(),
      items: rawItems is List
          ? rawItems.whereType<Map<String, dynamic>>().map((item) {
              return ShopItem(
                name: item['itemName'] as String? ?? '',
                quantity: double.tryParse('${item['quantity'] ?? 0}') ?? 0,
                unit: item['unit'] as String? ?? 'قطعة',
                imgUrl: item['imgUrl'] as String?,
                price: item['price']?.toString(),
                compareAtPrice: item['compareAtPrice']?.toString(),
                productId: (item['productId'] as num?)?.toInt(),
              );
            }).toList()
          : const [],
    );
  }).toList();
}

class OrderSummaryModel {
  final int id;
  final String formattedOrderId;
  final String type;
  final String status;
  final double deliveryCost;
  final double? collectedPrice;
  final String? address;
  final String? from;
  final String? to;
  final String receiverPhone;
  final String receiverName;
  final String? receiverAddress;
  final String? notes;
  final DateTime createdAt;
  final String? shippingType;
  final String? shipmentType;
  final String? senderName;
  final String? senderPhone;
  final String? senderAddress;
  final int? captainId;
  final String? captainName;
  final String? captainPhone;
  final List<ShopPlace> shops;
  final String? vehicleType;
  final ShipmentWorkflow workflow;
  final List<InternalShipment> shipments;

  const OrderSummaryModel({
    required this.id,
    required this.formattedOrderId,
    required this.type,
    required this.status,
    required this.deliveryCost,
    this.collectedPrice,
    this.address,
    this.from,
    this.to,
    required this.receiverPhone,
    required this.receiverName,
    this.receiverAddress,
    this.notes,
    required this.createdAt,
    this.shippingType,
    this.shipmentType,
    this.senderName,
    this.senderPhone,
    this.senderAddress,
    this.captainId,
    this.captainName,
    this.captainPhone,
    this.shops = const [],
    this.vehicleType,
    this.workflow = const ShipmentWorkflow(),
    this.shipments = const [],
  });

  factory OrderSummaryModel.fromJson(Map<String, dynamic> json) => OrderSummaryModel(
    id: json['id'] as int,
    formattedOrderId: json['formattedOrderId'] as String,
    type: json['type'] as String,
    status: json['status'] as String,
    deliveryCost: double.tryParse('${json['DeliveryCost'] ?? json['deliveryCost'] ?? 0}') ?? 0,
    collectedPrice: json['collectedPrice'] != null ? double.tryParse('${json['collectedPrice']}') : null,
    address: json['address'] as String?,
    from: json['from'] as String?,
    to: json['to'] as String?,
    receiverPhone: json['receiverPhone'] as String? ?? '',
    receiverName: json['receiverName'] as String? ?? '',
    receiverAddress: (json['receiverAddress'] ?? json['address']) as String?,
    notes: json['notes'] as String?,
    createdAt: DateTime.tryParse('${json['createdAt']}') ?? DateTime.now(),
    shippingType: json['ShippingType'] as String?,
    shipmentType: json['ShipmentType'] as String?,
    senderName: json['senderName'] as String?,
    senderPhone: json['senderPhone'] as String?,
    senderAddress: json['senderAddress'] as String?,
    captainId: json['captainId'] as int?,
    captainName: json['captainName'] as String?,
    captainPhone: json['captainPhone'] as String?,
    shops: _parseShops(json['shops']),
    vehicleType: json['vehicleType'] as String?,
    workflow: ShipmentWorkflow.fromJson(json),
    shipments: InternalShipment.parseList(json['shipments']),
  );

  RemoteOrderSummary toEntity() => RemoteOrderSummary(
    id: id,
    formattedOrderId: formattedOrderId,
    type: type,
    status: status,
    deliveryCost: deliveryCost,
    collectedPrice: collectedPrice,
    address: address,
    from: from,
    to: to,
    receiverPhone: receiverPhone,
    receiverName: receiverName,
    receiverAddress: receiverAddress,
    notes: notes,
    createdAt: createdAt,
    shippingType: shippingType,
    shipmentType: shipmentType,
    senderName: senderName,
    senderPhone: senderPhone,
    senderAddress: senderAddress,
    captainId: captainId,
    captainName: captainName,
    captainPhone: captainPhone,
    shops: shops,
    vehicleType: vehicleType,
    workflow: workflow,
    shipments: shipments,
  );
}
