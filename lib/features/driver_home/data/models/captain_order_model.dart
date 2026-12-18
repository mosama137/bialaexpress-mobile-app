import '../../domain/entities/captain_order_entity.dart';
import '../../../../core/models/shipment_workflow.dart';

/// Wraps `GET /captain/order` → `data: {captainId, order, orders}`.
/// `order` is null when nothing is available for this captain.
class AvailableOrderResponseModel {
  final int captainId;
  final CaptainOrderModel? order;
  final List<CaptainOrderModel> orders;

  const AvailableOrderResponseModel({
    required this.captainId,
    this.order,
    this.orders = const [],
  });

  factory AvailableOrderResponseModel.fromJson(Map<String, dynamic> json) {
    final rawOrder = json['order'];
    final rawOrders = json['orders'];
    if ((!json.containsKey('order') && rawOrders is! List) ||
        (rawOrder != null && rawOrder is! Map<String, dynamic>) ||
        (rawOrder is Map<String, dynamic> &&
            (rawOrder['orderStatus'] ?? rawOrder['status']) is! String)) {
      throw const FormatException('Invalid captain assignment');
    }
    final parsedOrder = rawOrder is Map<String, dynamic>
        ? CaptainOrderModel.fromJson(rawOrder)
        : null;
    final parsedOrders = rawOrders is List
        ? rawOrders
              .whereType<Map<String, dynamic>>()
              .where(
                (item) => (item['orderStatus'] ?? item['status']) is String,
              )
              .map(CaptainOrderModel.fromJson)
              .toList()
        : (parsedOrder != null
              ? <CaptainOrderModel>[parsedOrder]
              : const <CaptainOrderModel>[]);
    return AvailableOrderResponseModel(
      captainId: json['captainId'] as int? ?? 0,
      order: parsedOrder ?? parsedOrders.firstOrNull,
      orders: parsedOrders,
    );
  }
}

class CaptainShopItemModel {
  static CaptainShopItem fromJson(Map<String, dynamic> json) => CaptainShopItem(
    itemName: json['itemName'] as String? ?? '',
    quantity: double.tryParse('${json['quantity'] ?? 0}') ?? 0,
    unit: json['unit'] as String? ?? '',
    imgUrl: json['imgUrl'] as String?,
  );

  static Map<String, dynamic> toJson(CaptainShopItem item) => {
    'itemName': item.itemName,
    'quantity': item.quantity,
    'unit': item.unit,
    if (item.imgUrl != null) 'imgUrl': item.imgUrl,
  };
}

class CaptainShopDetailModel {
  static CaptainShopDetail fromJson(Map<String, dynamic> json) {
    final rawItems = json['items'];
    return CaptainShopDetail(
      id: json['id'] as int? ?? 0,
      storeId: (json['storeId'] as num?)?.toInt(),
      shopSequence: json['shopSequence'] as int? ?? 0,
      shopName: json['shopName'] as String? ?? '',
      items: rawItems is List
          ? rawItems
                .whereType<Map<String, dynamic>>()
                .map(CaptainShopItemModel.fromJson)
                .toList()
          : const [],
      status: json['status'] as String? ?? 'PENDING',
      paidAmount: json['paidAmount'] == null
          ? null
          : '${json['paidAmount']}'.trim().isEmpty
          ? null
          : '${json['paidAmount']}'.trim(),
      preparedAt: json['preparedAt'] != null
          ? DateTime.tryParse('${json['preparedAt']}')?.toLocal()
          : null,
    );
  }

  static Map<String, dynamic> toJson(CaptainShopDetail detail) => {
    'id': detail.id,
    if (detail.storeId != null) 'storeId': detail.storeId,
    'shopSequence': detail.shopSequence,
    'shopName': detail.shopName,
    'items': detail.items.map(CaptainShopItemModel.toJson).toList(),
    'status': detail.status,
    'paidAmount': detail.paidAmount,
    if (detail.preparedAt != null)
      'preparedAt': detail.preparedAt!.toIso8601String(),
  };
}

class CaptainShoppingDetailsModel {
  static CaptainShoppingDetails fromJson(Map<String, dynamic> json) {
    final rawShops = json['shops'];
    return CaptainShoppingDetails(
      id: json['id'] as int? ?? 0,
      shopCount: json['shopCount'] as int? ?? 0,
      shops: rawShops is List
          ? rawShops
                .whereType<Map<String, dynamic>>()
                .map(CaptainShopDetailModel.fromJson)
                .toList()
          : const [],
    );
  }

  static Map<String, dynamic> toJson(CaptainShoppingDetails details) => {
    'id': details.id,
    'shopCount': details.shopCount,
    'shops': details.shops.map(CaptainShopDetailModel.toJson).toList(),
  };
}

class CaptainOrderModel {
  final int id;
  final String formattedOrderId;
  final String type;
  final String status;
  final double deliveryCost;
  final double collectedPrice;
  final String? address;
  final String? serviceAreaId;
  final String? serviceAreaName;
  final CaptainOrderLocation? orderLocation;
  final String? from;
  final String? to;
  final String receiverPhone;
  final String receiverName;
  final String? notes;
  final DateTime createdAt;
  final CaptainShoppingDetails? shoppingDetails;
  final String? shippingType;
  final String? shipmentType;
  final String? senderName;
  final String? senderPhone;
  final String? senderAddress;
  final String? vehicleType;
  final ShipmentWorkflow workflow;
  final List<CaptainShipment> shipments;

  const CaptainOrderModel({
    required this.id,
    required this.formattedOrderId,
    required this.type,
    required this.status,
    required this.deliveryCost,
    this.collectedPrice = 0,
    this.address,
    this.serviceAreaId,
    this.serviceAreaName,
    this.orderLocation,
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
    this.vehicleType,
    this.workflow = const ShipmentWorkflow(),
    this.shipments = const [],
  });

  factory CaptainOrderModel.fromJson(Map<String, dynamic> json) {
    final rawShoppingDetails = json['shoppingDetails'];
    return CaptainOrderModel(
      id: json['id'] as int,
      formattedOrderId:
          json['order_id'] as String? ??
          json['formattedOrderId'] as String? ??
          '#${json['id']}',
      type: json['type'] as String? ?? 'SHOPPING',
      // Backend key is `orderStatus` on GET /captain/order; `status` covers
      // other endpoints that don't prefix it (e.g. accept response).
      status:
          json['orderStatus'] as String? ??
          json['status'] as String? ??
          'PENDING',
      // Backend sends the cost as a decimal string under a capitalised key.
      deliveryCost:
          double.tryParse(
            '${json['DeliveryCost'] ?? json['deliveryCost'] ?? 0}',
          ) ??
          0,
      collectedPrice: double.tryParse('${json['collectedPrice'] ?? 0}') ?? 0,
      // Shopping orders nest the delivery address under `shoppingDetails`
      // (backend groups it with shop-count/shops); shipping orders send it
      // at the top level. Fall back to the nested one so both surface it.
      address:
          (json['receiverAddress'] ?? json['address']) as String? ??
          (rawShoppingDetails is Map<String, dynamic>
              ? rawShoppingDetails['address'] as String?
              : null),
      serviceAreaId: json['serviceAreaId']?.toString(),
      serviceAreaName: json['serviceAreaName']?.toString(),
      orderLocation: CaptainOrderLocation.tryFromJson(json['orderLocation']),
      from: json['from'] as String?,
      to: json['to'] as String?,
      receiverPhone: json['receiverPhone'] as String? ?? '',
      receiverName: json['receiverName'] as String? ?? '',
      notes: json['notes'] as String?,
      createdAt: DateTime.tryParse('${json['createdAt']}') ?? DateTime.now(),
      shoppingDetails: rawShoppingDetails is Map<String, dynamic>
          ? CaptainShoppingDetailsModel.fromJson(rawShoppingDetails)
          : null,
      shippingType: json['ShippingType'] as String?,
      shipmentType: json['ShipmentType'] as String?,
      senderName: json['senderName'] as String?,
      senderPhone: json['senderPhone'] as String?,
      senderAddress: json['senderAddress'] as String?,
      vehicleType: json['vehicleType'] as String?,
      workflow: ShipmentWorkflow.fromJson(json),
      shipments:
          (json['shipments'] as List? ?? const [])
              .map(
                (item) =>
                    CaptainShipment.fromJson(item as Map<String, dynamic>),
              )
              .toList()
            ..sort((a, b) => a.sequence.compareTo(b.sequence)),
    );
  }

  Map<String, dynamic> toJson() => {
    'id': id,
    'formattedOrderId': formattedOrderId,
    'type': type,
    'status': status,
    'DeliveryCost': deliveryCost.toString(),
    'collectedPrice': collectedPrice.toString(),
    'address': address,
    if (serviceAreaId != null) 'serviceAreaId': serviceAreaId,
    if (serviceAreaName != null) 'serviceAreaName': serviceAreaName,
    if (orderLocation != null) 'orderLocation': orderLocation!.toJson(),
    'from': from,
    'to': to,
    'receiverPhone': receiverPhone,
    'receiverName': receiverName,
    'notes': notes,
    'createdAt': createdAt.toIso8601String(),
    if (shoppingDetails != null)
      'shoppingDetails': CaptainShoppingDetailsModel.toJson(shoppingDetails!),
    'ShippingType': shippingType,
    'ShipmentType': shipmentType,
    'senderName': senderName,
    'senderPhone': senderPhone,
    'senderAddress': senderAddress,
    'vehicleType': vehicleType,
    ...workflow.toJson(),
    'shipments': shipments.map((item) => item.toJson()).toList(),
  };

  CaptainOrderEntity toEntity() => CaptainOrderEntity(
    id: id,
    formattedOrderId: formattedOrderId,
    type: type == 'SHIPPING'
        ? CaptainOrderType.shipping
        : CaptainOrderType.shopping,
    status: status,
    deliveryCost: deliveryCost,
    collectedPrice: collectedPrice,
    address: address,
    serviceAreaId: serviceAreaId,
    serviceAreaName: serviceAreaName,
    orderLocation: orderLocation,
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
    vehicleType: vehicleType,
    workflow: workflow,
    shipments: shipments,
  );
}

/// `POST /captain/order/accept` → `data: {orderId, status, captain: {...}}`.
class AcceptOrderResponseModel {
  final int orderId;
  final String status;

  const AcceptOrderResponseModel({required this.orderId, required this.status});

  factory AcceptOrderResponseModel.fromJson(Map<String, dynamic> json) =>
      AcceptOrderResponseModel(
        orderId: json['orderId'] as int,
        status: json['status'] as String,
      );
}
