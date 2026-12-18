import 'package:equatable/equatable.dart';
import '../../../../core/models/shipment_workflow.dart';
import '../../../../core/models/internal_shipment.dart' show moneyCents;

enum CaptainOrderType { shopping, shipping }

class CaptainShipment extends Equatable {
  final int id;
  final int sequence;
  final String receiverName;
  final String receiverPhone;
  final String receiverAddress;
  final String? notes;
  final String collectedPrice;
  final String status;
  final DateTime? deliveredAt;
  final ShipmentOutcome outcome;

  const CaptainShipment({
    required this.id,
    required this.sequence,
    required this.receiverName,
    required this.receiverPhone,
    required this.receiverAddress,
    this.notes,
    required this.collectedPrice,
    required this.status,
    this.deliveredAt,
    this.outcome = const ShipmentOutcome(),
  });

  bool get isCompleted => status == 'COMPLETED';
  String get label => 'الشحنة ${arabicNumber(sequence)}';

  static String arabicNumber(int value) => value
      .toString()
      .split('')
      .map((digit) => '٠١٢٣٤٥٦٧٨٩'[int.parse(digit)])
      .join();

  factory CaptainShipment.fromJson(Map<String, dynamic> json) =>
      CaptainShipment(
        id: json['id'] as int,
        sequence: json['sequence'] as int,
        receiverName: json['receiverName'] as String? ?? '',
        receiverPhone: json['receiverPhone'] as String? ?? '',
        receiverAddress: json['receiverAddress'] as String? ?? '',
        notes: json['notes'] as String?,
        collectedPrice: '${json['collectedPrice'] ?? '0'}',
        status: json['status'] as String? ?? 'PENDING',
        deliveredAt: DateTime.tryParse('${json['deliveredAt']}'),
        outcome: ShipmentOutcome.fromJson(json),
      );

  Map<String, dynamic> toJson() => {
    'id': id,
    'sequence': sequence,
    'receiverName': receiverName,
    'receiverPhone': receiverPhone,
    'receiverAddress': receiverAddress,
    'notes': notes,
    'collectedPrice': collectedPrice,
    'status': status,
    'deliveredAt': deliveredAt?.toIso8601String(),
    ...outcome.toJson(),
  };

  CaptainShipment completed() => CaptainShipment(
    id: id,
    sequence: sequence,
    receiverName: receiverName,
    receiverPhone: receiverPhone,
    receiverAddress: receiverAddress,
    notes: notes,
    collectedPrice: collectedPrice,
    status: 'COMPLETED',
    // The mutation does not return a timestamp; only GET supplies it.
    deliveredAt: deliveredAt,
    outcome: outcome,
  );

  @override
  List<Object?> get props => [
    id,
    sequence,
    receiverName,
    receiverPhone,
    receiverAddress,
    notes,
    collectedPrice,
    status,
    deliveredAt,
    outcome,
  ];
}

class CaptainShipmentDelivery {
  final int orderId;
  final int shipmentId;
  final String status;
  final CaptainWorkflowUpdate? workflowUpdate;

  const CaptainShipmentDelivery({
    required this.orderId,
    required this.shipmentId,
    required this.status,
    this.workflowUpdate,
  });
}

enum ShipmentAction { pickup, finalizePickup, deliver, cancel, confirmReturns }

/// Mutation DTO, deliberately not a full captain order.
class CaptainWorkflowUpdate {
  final int orderId;
  final int? shipmentId;
  final String status;
  final String deliveryCost;
  final ShipmentWorkflow workflow;
  final List<CaptainShipment> shipments;

  CaptainWorkflowUpdate.fromJson(Map<String, dynamic> json)
    : orderId = json['orderId'] as int,
      shipmentId = json['shipmentId'] as int?,
      status = json['status'] as String,
      deliveryCost = json['DeliveryCost'] as String,
      workflow = ShipmentWorkflow.fromJson(json),
      shipments = (json['shipments'] as List)
          .map(
            (child) => CaptainShipment.fromJson(child as Map<String, dynamic>),
          )
          .toList() {
    moneyCents(deliveryCost);
    if (workflow.originalDeliveryCost != null) {
      moneyCents(workflow.originalDeliveryCost!);
    }
    if (!workflow.isV2 ||
        !workflow.isKnown ||
        shipments.isEmpty ||
        (json['shipments'] as List).any((raw) {
          final child = raw as Map<String, dynamic>;
          return !const [
                'receiverName',
                'receiverPhone',
                'receiverAddress',
                'collectedPrice',
                'status',
                'pickupStatus',
              ].every((key) => child[key] is String) ||
              !const [
                'notes',
                'deliveredAt',
                'pickupDecidedAt',
                'cancelReason',
                'cancelNote',
                'cancelledAt',
                'returnedAt',
              ].every(child.containsKey);
        }) ||
        !json.containsKey('originalDeliveryCost') ||
        !json.containsKey('pickupFinalizedAt') ||
        !json.containsKey('returnsConfirmedAt') ||
        !['IN_PROGRESS', 'COMPLETED', 'CANCELLED'].contains(status) ||
        ((status != 'IN_PROGRESS') != (workflow.phase == 'CLOSED')) ||
        shipments.any(
          (s) =>
              ![
                'UNDECIDED',
                'PICKED_UP',
                'REJECTED',
              ].contains(s.outcome.pickupStatus) ||
              !['PENDING', 'COMPLETED', 'CANCELLED'].contains(s.status),
        )) {
      throw const FormatException('Invalid workflow response');
    }
  }

  CaptainOrderEntity merge(CaptainOrderEntity order) {
    if (order.id != orderId ||
        shipments.length != order.shipments.length ||
        shipments.map((s) => s.id).toSet().length != shipments.length ||
        shipments.any(
          (s) => !order.shipments.any(
            (old) => old.id == s.id && old.sequence == s.sequence,
          ),
        )) {
      throw const FormatException('Mismatched workflow children');
    }
    return order.copyWith(
      status: status,
      deliveryCost: double.parse(deliveryCost),
      workflow: workflow,
      shipments: shipments,
    );
  }
}

class CaptainShopItem extends Equatable {
  final String itemName;
  final double quantity;
  final String unit;
  final String? imgUrl;

  const CaptainShopItem({
    required this.itemName,
    required this.quantity,
    required this.unit,
    this.imgUrl,
  });

  @override
  List<Object?> get props => [itemName, quantity, unit, imgUrl];
}

class CaptainShopDetail extends Equatable {
  final int id;
  final int? storeId;
  final int shopSequence;
  final String shopName;
  final List<CaptainShopItem> items;
  final String status;
  final String? paidAmount;
  final DateTime? preparedAt;

  const CaptainShopDetail({
    required this.id,
    this.storeId,
    required this.shopSequence,
    required this.shopName,
    required this.items,
    required this.status,
    this.paidAmount,
    this.preparedAt,
  });

  bool get isPrepared => preparedAt != null;

  @override
  List<Object?> get props => [
    id,
    storeId,
    shopSequence,
    shopName,
    items,
    status,
    paidAmount,
    preparedAt,
  ];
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

  int? get paidTotalCents {
    if (shops.isEmpty) return null;
    var total = 0;
    for (final shop in shops) {
      final amount = shop.paidAmount;
      if (amount == null || amount.trim().isEmpty) return null;
      try {
        total += moneyCents(amount.trim());
      } on FormatException {
        return null;
      }
    }
    return total;
  }

  @override
  List<Object?> get props => [id, shopCount, shops];
}

class CaptainOrderLocation extends Equatable {
  final double latitude;
  final double longitude;
  final double? accuracy;
  final DateTime? capturedAt;

  const CaptainOrderLocation({
    required this.latitude,
    required this.longitude,
    this.accuracy,
    this.capturedAt,
  });

  Uri get googleMapsUri => Uri.https(
    'www.google.com',
    '/maps/search/',
    {
      'api': '1',
      'query': '${latitude.toStringAsFixed(7)},${longitude.toStringAsFixed(7)}',
    },
  );

  bool get isApproximate => accuracy != null && accuracy! > 100;

  static double? _parseDouble(dynamic value) {
    if (value is num) {
      final result = value.toDouble();
      return result.isFinite ? result : null;
    }
    if (value is String) {
      final result = double.tryParse(value.trim());
      return result != null && result.isFinite ? result : null;
    }
    return null;
  }

  static CaptainOrderLocation? tryFromJson(dynamic raw) {
    if (raw is! Map<String, dynamic>) return null;
    final latitude = _parseDouble(raw['latitude']);
    final longitude = _parseDouble(raw['longitude']);
    if (latitude == null ||
        longitude == null ||
        latitude.abs() > 90 ||
        longitude.abs() > 180) {
      return null;
    }
    final rawAccuracy = _parseDouble(raw['accuracy']);
    final accuracy = rawAccuracy != null && rawAccuracy > 0 ? rawAccuracy : null;
    final capturedAt = raw['capturedAt'] != null
        ? DateTime.tryParse('${raw['capturedAt']}')?.toLocal()
        : null;
    return CaptainOrderLocation(
      latitude: latitude,
      longitude: longitude,
      accuracy: accuracy,
      capturedAt: capturedAt,
    );
  }

  Map<String, dynamic> toJson() => {
    'latitude': latitude,
    'longitude': longitude,
    if (accuracy != null) 'accuracy': accuracy,
    if (capturedAt != null) 'capturedAt': capturedAt!.toUtc().toIso8601String(),
  };

  @override
  List<Object?> get props => [latitude, longitude, accuracy, capturedAt];
}

class CaptainOrderEntity extends Equatable {
  final int id;
  final String formattedOrderId;
  final CaptainOrderType type;
  final String status; // 'PENDING' | 'IN_PROGRESS'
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

  /// Only set for SHOPPING orders.
  final CaptainShoppingDetails? shoppingDetails;

  /// Only set for SHIPPING orders.
  final String? shippingType; // 'INTERNAL' | 'EXTERNAL'
  final String? shipmentType; // e.g. كيس / طرد / شوال
  final String? senderName;
  final String? senderPhone;
  final String? senderAddress;
  final String? vehicleType;
  final ShipmentWorkflow workflow;
  final List<CaptainShipment> shipments;

  const CaptainOrderEntity({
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

  bool get isPending => status == 'PENDING';
  bool get supportsOffer =>
      workflow.isLegacy ||
      (workflow.isV2 && (workflow.phase == null || workflow.isKnown));
  bool get isInProgress => status == 'IN_PROGRESS';
  bool get isConfirmedTerminal =>
      workflow.isV2 &&
      workflow.phase == 'CLOSED' &&
      (status == 'COMPLETED' || status == 'CANCELLED');
  bool get hasShipments => shipments.isNotEmpty;
  bool canDeliverShipment(CaptainShipment child) =>
      isInProgress &&
      child.status == 'PENDING' &&
      (workflow.isLegacy ||
          (workflow.isV2 &&
              workflow.phase == 'DELIVERY' &&
              child.outcome.pickupStatus == 'PICKED_UP'));
  bool get canFinalizePickup =>
      isInProgress &&
      workflow.isV2 &&
      workflow.phase == 'PICKUP' &&
      hasShipments;
  int get deliveredShipmentCount =>
      shipments.where((s) => s.isCompleted).length;
  List<CaptainShipment> get numberedShipments =>
      List.of(shipments)..sort((a, b) => a.sequence.compareTo(b.sequence));
  String get shipmentProgress =>
      'تم تسليم ${CaptainShipment.arabicNumber(deliveredShipmentCount)} من ${CaptainShipment.arabicNumber(shipments.length)}';
  String get vehicleLabel => switch (vehicleType) {
    'MOTORCYCLE' => 'موتوسيكل',
    'TOKTOK' => 'توك توك',
    'CAR' => 'سيارة',
    _ => 'غير محدد',
  };

  /// Pickup/route summary for display — shopping orders use `address`, shipping orders use `from`.
  String get routeFrom => from ?? address ?? 'غير محدد';

  /// Drop-off summary for display — falls back through `to`, then the
  /// receiver's name, to a friendly Arabic placeholder if both are blank.
  String get routeTo {
    if (to != null && to!.trim().isNotEmpty) return to!;
    if (receiverName.trim().isNotEmpty) return receiverName;
    return 'غير محدد';
  }

  CaptainOrderEntity copyWith({
    String? status,
    List<CaptainShipment>? shipments,
    double? deliveryCost,
    ShipmentWorkflow? workflow,
  }) => CaptainOrderEntity(
    id: id,
    formattedOrderId: formattedOrderId,
    type: type,
    status: status ?? this.status,
    deliveryCost: deliveryCost ?? this.deliveryCost,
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
    workflow: workflow ?? this.workflow,
    shipments: shipments ?? this.shipments,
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
    serviceAreaId,
    serviceAreaName,
    orderLocation,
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
    vehicleType,
    workflow,
    shipments,
  ];
}
