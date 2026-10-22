import 'package:equatable/equatable.dart';
import '../../../../core/models/internal_shipment.dart';
import '../../../../core/models/shipment_workflow.dart';
import '../../../customer_shop/presentation/cubit/shop_state.dart' show ShopPlace;

enum OrderType { shipping, shopping }

class ShippingOrderDetails extends Equatable {
  final String receiverName;
  final String receiverPhone;
  final String? address; // internal شحن
  final String? routeFrom; // external شحن
  final String? routeTo; // external شحن
  final String? notes;
  final String? shipmentType;
  final double? collectionPrice;
  final String? captainName;
  final String? captainPhone;
  final String? senderName;
  final String? senderPhone;
  final String? senderAddress;
  final int? shippingOrderId;
  final String? vehicleType;
  final ShipmentWorkflow workflow;
  final String? parentStatus;
  final List<InternalShipment> shipments;

  int get collectionTotalCents => shipments.fold(0, (sum, child) => sum + child.collectionCents);

  const ShippingOrderDetails({
    required this.receiverName,
    required this.receiverPhone,
    this.address,
    this.routeFrom,
    this.routeTo,
    this.notes,
    this.shipmentType,
    this.collectionPrice,
    this.captainName,
    this.captainPhone,
    this.senderName,
    this.senderPhone,
    this.senderAddress,
    this.shippingOrderId,
    this.vehicleType,
    this.workflow = const ShipmentWorkflow(),
    this.parentStatus,
    this.shipments = const [],
  });

  Map<String, dynamic> toJson() => {
    'receiverName': receiverName,
    'receiverPhone': receiverPhone,
    'address': address,
    'routeFrom': routeFrom,
    'routeTo': routeTo,
    'notes': notes,
    'shipmentType': shipmentType,
    'collectionPrice': collectionPrice,
    'captainName': captainName,
    'captainPhone': captainPhone,
    'senderName': senderName,
    'senderPhone': senderPhone,
    'senderAddress': senderAddress,
    'shippingOrderId': shippingOrderId,
    'vehicleType': vehicleType,
    ...workflow.toJson(),
    'parentStatus': parentStatus,
    'shipments': shipments.map((s) => s.toJson()).toList(),
  };

  factory ShippingOrderDetails.fromJson(Map<String, dynamic> json) => ShippingOrderDetails(
    receiverName: json['receiverName'] as String,
    receiverPhone: json['receiverPhone'] as String,
    address: json['address'] as String?,
    routeFrom: json['routeFrom'] as String?,
    routeTo: json['routeTo'] as String?,
    notes: json['notes'] as String?,
    shipmentType: json['shipmentType'] as String?,
    collectionPrice: (json['collectionPrice'] as num?)?.toDouble(),
    captainName: json['captainName'] as String?,
    captainPhone: json['captainPhone'] as String?,
    senderName: json['senderName'] as String?,
    senderPhone: json['senderPhone'] as String?,
    senderAddress: json['senderAddress'] as String?,
    shippingOrderId: json['shippingOrderId'] as int?,
    vehicleType: json['vehicleType'] as String?,
    workflow: ShipmentWorkflow.fromJson(json),
    parentStatus: json['parentStatus'] as String?,
    shipments: InternalShipment.parseList(json['shipments']),
  );

  @override
  List<Object?> get props => [
    receiverName,
    receiverPhone,
    address,
    routeFrom,
    routeTo,
    notes,
    shipmentType,
    collectionPrice,
    captainName,
    captainPhone,
    senderName,
    senderPhone,
    senderAddress,
    shippingOrderId,
    vehicleType,
    workflow,
    parentStatus,
    shipments,
  ];
}

class ShoppingOrderDetails extends Equatable {
  final String receiverName;
  final String receiverPhone;
  final String address;
  final List<ShopPlace> places;
  final String? captainName;
  final String? captainPhone;

  const ShoppingOrderDetails({
    required this.receiverName,
    required this.receiverPhone,
    required this.address,
    required this.places,
    this.captainName,
    this.captainPhone,
  });

  int? get paidTotalCents {
    if (places.isEmpty) return null;
    var total = 0;
    for (final place in places) {
      final amount = place.paidAmount;
      if (amount == null || amount.trim().isEmpty) return null;
      try {
        total += moneyCents(amount.trim());
      } on FormatException {
        return null;
      }
    }
    return total;
  }

  Map<String, dynamic> toJson() => {
    'receiverName': receiverName,
    'receiverPhone': receiverPhone,
    'address': address,
    'places': places.map((p) => p.toJson()).toList(),
    'captainName': captainName,
    'captainPhone': captainPhone,
  };

  factory ShoppingOrderDetails.fromJson(Map<String, dynamic> json) => ShoppingOrderDetails(
    receiverName: json['receiverName'] as String,
    receiverPhone: json['receiverPhone'] as String,
    address: json['address'] as String,
    places: (json['places'] as List).map((p) => ShopPlace.fromJson(p as Map<String, dynamic>)).toList(),
    captainName: json['captainName'] as String?,
    captainPhone: json['captainPhone'] as String?,
  );

  @override
  List<Object?> get props => [receiverName, receiverPhone, address, places, captainName, captainPhone];
}

class HistoryOrder extends Equatable {
  final String orderId;
  final String? formattedOrderId;
  final OrderType type;
  final String status;
  final String date;
  final double totalPrice;
  final bool isActive; // e.g. true for 'قيد التنفيذ'/'قيد الانتظار', false for 'تم التوصيل'
  final bool canCancel; // true only while the order can still be cancelled (PENDING)
  final Object? details; // ShippingOrderDetails | ShoppingOrderDetails | null (no local cache / not this session)

  const HistoryOrder({
    required this.orderId,
    this.formattedOrderId,
    required this.type,
    required this.status,
    required this.date,
    required this.totalPrice,
    required this.isActive,
    this.canCancel = false,
    this.details,
  });

  /// `formattedOrderId` already includes the leading '#' when present (e.g. "#SHP-202608022874").
  String get displayLabel => formattedOrderId ?? '#$orderId';

  HistoryOrder copyWith({Object? details}) => HistoryOrder(
    orderId: orderId,
    formattedOrderId: formattedOrderId,
    type: type,
    status: status,
    date: date,
    totalPrice: totalPrice,
    isActive: isActive,
    canCancel: canCancel,
    details: details,
  );

  Map<String, dynamic> toJson() => {
    'orderId': orderId,
    'formattedOrderId': formattedOrderId,
    'type': type.name,
    'status': status,
    'date': date,
    'totalPrice': totalPrice,
    'isActive': isActive,
    'canCancel': canCancel,
    'details': switch (details) {
      ShippingOrderDetails d => d.toJson(),
      ShoppingOrderDetails d => d.toJson(),
      _ => null,
    },
  };

  factory HistoryOrder.fromJson(Map<String, dynamic> json) {
    final type = OrderType.values.byName(json['type'] as String);
    final rawDetails = json['details'] as Map<String, dynamic>?;
    return HistoryOrder(
      orderId: json['orderId'] as String,
      formattedOrderId: json['formattedOrderId'] as String?,
      type: type,
      status: json['status'] as String,
      date: json['date'] as String,
      totalPrice: (json['totalPrice'] as num).toDouble(),
      isActive: json['isActive'] as bool,
      canCancel: json['canCancel'] as bool? ?? false,
      details: rawDetails == null
          ? null
          : type == OrderType.shipping
          ? ShippingOrderDetails.fromJson(rawDetails)
          : ShoppingOrderDetails.fromJson(rawDetails),
    );
  }

  @override
  List<Object?> get props => [orderId, formattedOrderId, type, status, date, totalPrice, isActive, canCancel, details];
}
