import 'package:equatable/equatable.dart';
import '../../../../core/models/internal_shipment.dart';
import '../../../../core/models/shipment_workflow.dart';
import '../../../customer_shop/presentation/cubit/shop_state.dart'
    show ShopPlace;
import 'history_order.dart';
import 'order_status_mapper.dart';

class RemoteOrderSummary extends Equatable {
  final int id;
  final String formattedOrderId;
  final String type; // 'SHOPPING' | 'SHIPPING'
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

  const RemoteOrderSummary({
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

  Map<String, dynamic> toJson() => {
    'id': id,
    'formattedOrderId': formattedOrderId,
    'type': type,
    'status': status,
    'deliveryCost': deliveryCost,
    'collectedPrice': collectedPrice,
    'address': address,
    'from': from,
    'to': to,
    'receiverPhone': receiverPhone,
    'receiverName': receiverName,
    'receiverAddress': receiverAddress,
    'notes': notes,
    'createdAt': createdAt.toIso8601String(),
    'shippingType': shippingType,
    'shipmentType': shipmentType,
    'senderName': senderName,
    'senderPhone': senderPhone,
    'senderAddress': senderAddress,
    'captainId': captainId,
    'captainName': captainName,
    'captainPhone': captainPhone,
    'shops': shops.map((p) => p.toJson()).toList(),
    'vehicleType': vehicleType,
    ...workflow.toJson(),
    'shipments': shipments.map((s) => s.toJson()).toList(),
  };

  factory RemoteOrderSummary.fromJson(Map<String, dynamic> json) =>
      RemoteOrderSummary(
        id: json['id'] as int,
        formattedOrderId: json['formattedOrderId'] as String,
        type: json['type'] as String,
        status: json['status'] as String,
        deliveryCost: (json['deliveryCost'] as num).toDouble(),
        collectedPrice: (json['collectedPrice'] as num?)?.toDouble(),
        address: json['address'] as String?,
        from: json['from'] as String?,
        to: json['to'] as String?,
        receiverPhone: json['receiverPhone'] as String,
        receiverName: json['receiverName'] as String,
        receiverAddress:
            (json['receiverAddress'] ?? json['address']) as String?,
        notes: json['notes'] as String?,
        createdAt: DateTime.parse(json['createdAt'] as String),
        shippingType: json['shippingType'] as String?,
        shipmentType: json['shipmentType'] as String?,
        senderName: json['senderName'] as String?,
        senderPhone: json['senderPhone'] as String?,
        senderAddress: json['senderAddress'] as String?,
        vehicleType: json['vehicleType'] as String?,
        workflow: ShipmentWorkflow.fromJson(json),
        shipments: InternalShipment.parseList(json['shipments']),
        captainId: json['captainId'] as int?,
        captainName: json['captainName'] as String?,
        captainPhone: json['captainPhone'] as String?,
        shops: (json['shops'] as List? ?? const [])
            .cast<Map<String, dynamic>>()
            .map(ShopPlace.fromJson)
            .toList(),
      );

  HistoryOrder toHistoryOrder() {
    final statusInfo = mapOrderStatus(status);
    final isShopping = type != 'SHIPPING';
    return HistoryOrder(
      orderId: id.toString(),
      formattedOrderId: formattedOrderId,
      type: isShopping ? OrderType.shopping : OrderType.shipping,
      status: statusInfo.label,
      date:
          '${createdAt.year}-${createdAt.month.toString().padLeft(2, '0')}-${createdAt.day.toString().padLeft(2, '0')}',
      totalPrice: deliveryCost,
      isActive: statusInfo.isActive,
      canCancel:
          (workflow.isLegacy ||
              (workflow.isV2 &&
                  (workflow.phase == null || workflow.isKnown))) &&
          statusInfo.canCancel &&
          !shipments.any((s) => s.isCompleted),
      details: isShopping
          ? ShoppingOrderDetails(
              receiverName: receiverName,
              receiverPhone: receiverPhone,
              address: receiverAddress ?? address ?? '',
              places: shops,
              captainName: captainName,
              captainPhone: captainPhone,
            )
          : ShippingOrderDetails(
              receiverName: receiverName,
              receiverPhone: receiverPhone,
              address: receiverAddress ?? address,
              senderName: senderName,
              senderPhone: senderPhone,
              senderAddress: senderAddress,
              vehicleType: vehicleType,
              workflow: workflow,
              parentStatus: status,
              shipments: shipments,
              routeFrom: from,
              routeTo: to,
              notes: notes,
              shipmentType: shipmentType,
              collectionPrice: collectedPrice,
              captainName: captainName,
              captainPhone: captainPhone,
            ),
    );
  }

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
    receiverAddress,
    notes,
    createdAt,
    shippingType,
    shipmentType,
    senderName,
    senderPhone,
    senderAddress,
    captainId,
    captainName,
    captainPhone,
    shops,
    vehicleType,
    workflow,
    shipments,
  ];
}
