import 'package:equatable/equatable.dart';
import 'shipment_workflow.dart';

/// Decimal wire money, converted without binary floating-point arithmetic.
int moneyCents(String value) {
  if (!RegExp(r'^(0|[1-9][0-9]{0,7})(\.[0-9]{1,2})?$').hasMatch(value)) {
    throw const FormatException('Invalid money');
  }
  final parts = value.split('.');
  return int.parse(parts.first) * 100 +
      (parts.length == 1 ? 0 : int.parse(parts[1].padRight(2, '0')));
}

String centsMoney(int cents) =>
    '${cents ~/ 100}.${(cents % 100).toString().padLeft(2, '0')}';

int internalDeliveryCents(int unitCents, int count, {int discount = 0}) {
  if (unitCents < 0 ||
      count < 1 ||
      count > 6 ||
      discount < 0 ||
      discount > 100) {
    throw const FormatException('Invalid internal price');
  }
  return (unitCents * count * (100 - discount) + 50) ~/ 100;
}

String shipmentNumber(int number) => number
    .toString()
    .split('')
    .map((digit) => '٠١٢٣٤٥٦٧٨٩'[int.parse(digit)])
    .join();

String shippingVehicleLabel(String type) => switch (type) {
  'MOTORCYCLE' => 'موتوسيكل',
  'TOKTOK' => 'توك توك',
  'CAR' => 'سيارة',
  _ => type,
};

class ShippingVehicleCatalog {
  final bool enabled;
  final List<String> vehicleTypes;
  const ShippingVehicleCatalog({
    required this.enabled,
    required this.vehicleTypes,
  });

  factory ShippingVehicleCatalog.fromJson(Map<String, dynamic> json) {
    final enabled = json['enabled'];
    final types = json['vehicleTypes'];
    if (enabled is! bool ||
        types is! List ||
        types.any((v) => !const ['MOTORCYCLE', 'TOKTOK', 'CAR'].contains(v))) {
      throw const FormatException('Invalid vehicle catalog');
    }
    return ShippingVehicleCatalog(
      enabled: enabled,
      vehicleTypes: List.unmodifiable(types.cast<String>().toSet()),
    );
  }
}

class InternalShipment extends Equatable {
  final int id;
  final int sequence;
  final String receiverName;
  final String receiverPhone;
  final String receiverAddress;
  final String notes;
  final String collectedPrice;
  final String status;
  final DateTime? deliveredAt;
  final ShipmentOutcome outcome;

  const InternalShipment({
    required this.id,
    required this.sequence,
    required this.receiverName,
    required this.receiverPhone,
    required this.receiverAddress,
    required this.notes,
    required this.collectedPrice,
    required this.status,
    this.deliveredAt,
    this.outcome = const ShipmentOutcome(),
  });

  bool get isCompleted => status == 'COMPLETED';
  int get collectionCents => moneyCents(collectedPrice);

  factory InternalShipment.fromJson(Map<String, dynamic> json) =>
      InternalShipment(
        id: json['id'] as int,
        sequence: json['sequence'] as int,
        receiverName: json['receiverName'] as String,
        receiverPhone: json['receiverPhone'] as String,
        receiverAddress: json['receiverAddress'] as String,
        notes: json['notes'] as String,
        collectedPrice: json['collectedPrice'] as String,
        status: json['status'] as String,
        outcome: ShipmentOutcome.fromJson(json),
        deliveredAt: json['deliveredAt'] == null
            ? null
            : DateTime.parse(json['deliveredAt'] as String),
      );

  static List<InternalShipment> parseList(dynamic raw) {
    final items =
        (raw as List? ?? const [])
            .map(
              (item) => InternalShipment.fromJson(item as Map<String, dynamic>),
            )
            .toList()
          ..sort((a, b) => a.sequence.compareTo(b.sequence));
    return List.unmodifiable(items);
  }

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
