import 'package:equatable/equatable.dart';

/// Shared wire/cache metadata. Missing versions are shipped legacy orders.
class ShipmentWorkflow extends Equatable {
  final int? version;
  final String? phase;
  final int pickupRevision;
  final String? originalDeliveryCost;
  final DateTime? pickupFinalizedAt;
  final DateTime? returnsConfirmedAt;

  const ShipmentWorkflow({
    this.version,
    this.phase,
    this.pickupRevision = 0,
    this.originalDeliveryCost,
    this.pickupFinalizedAt,
    this.returnsConfirmedAt,
  });

  bool get isLegacy => version == null || version == 1;
  bool get isV2 => version == 2;
  bool get isKnown =>
      isLegacy ||
      (isV2 &&
          const ['PICKUP', 'DELIVERY', 'RETURNS', 'CLOSED'].contains(phase));
  String get label => !isKnown
      ? 'مسار غير مدعوم، يرجى تحديث التطبيق'
      : switch (phase) {
          'PICKUP' => 'استلام الشحنات من الراسل',
          'DELIVERY' => 'قيد التوصيل',
          'RETURNS' => 'إرجاع الشحنات الملغاة إلى الراسل',
          'CLOSED' => 'تم إنهاء الطلب',
          _ => 'قيد التوصيل',
        };

  factory ShipmentWorkflow.fromJson(Map<String, dynamic> json) =>
      ShipmentWorkflow(
        version: json['workflowVersion'] as int?,
        phase: json['phase'] as String?,
        pickupRevision: json['pickupRevision'] as int? ?? 0,
        originalDeliveryCost: json['originalDeliveryCost'] as String?,
        pickupFinalizedAt: DateTime.tryParse('${json['pickupFinalizedAt']}'),
        returnsConfirmedAt: DateTime.tryParse('${json['returnsConfirmedAt']}'),
      );

  Map<String, dynamic> toJson() => {
    'workflowVersion': version,
    'phase': phase,
    'pickupRevision': pickupRevision,
    'originalDeliveryCost': originalDeliveryCost,
    'pickupFinalizedAt': pickupFinalizedAt?.toIso8601String(),
    'returnsConfirmedAt': returnsConfirmedAt?.toIso8601String(),
  };

  @override
  List<Object?> get props => [
    version,
    phase,
    pickupRevision,
    originalDeliveryCost,
    pickupFinalizedAt,
    returnsConfirmedAt,
  ];
}

const shipmentCancelReasons = {
  'NO_ANSWER': 'لا يوجد رد',
  'REFUSED': 'رفض الاستلام',
  'WRONG_ADDRESS': 'عنوان غير صحيح',
  'OTHER': 'سبب آخر',
};

class ShipmentOutcome extends Equatable {
  final String? pickupStatus;
  final DateTime? pickupDecidedAt;
  final String? cancelReason;
  final String? cancelNote;
  final DateTime? cancelledAt;
  final DateTime? returnedAt;

  const ShipmentOutcome({
    this.pickupStatus,
    this.pickupDecidedAt,
    this.cancelReason,
    this.cancelNote,
    this.cancelledAt,
    this.returnedAt,
  });

  bool get isDecided =>
      pickupStatus == 'PICKED_UP' || pickupStatus == 'REJECTED';
  String label(
    String status, {
    required ShipmentWorkflow workflow,
    required String? parentStatus,
  }) {
    if (workflow.isLegacy) {
      if (status == 'COMPLETED') return 'تم التوصيل';
      if (status == 'CANCELLED' || parentStatus == 'CANCELLED') return 'ملغاة';
      return status == 'PENDING' ? 'في انتظار التوصيل' : 'حالة غير مدعومة';
    }
    if (!workflow.isV2 || (workflow.phase != null && !workflow.isKnown)) {
      return 'مسار غير مدعوم، يرجى تحديث التطبيق';
    }
    if (parentStatus == 'CANCELLED' &&
        (pickupStatus == null || pickupStatus == 'UNDECIDED')) {
      return 'ملغاة قبل الاستلام من الراسل';
    }
    if (pickupStatus == 'REJECTED') return 'لم يتم استلامها من الراسل';
    if (status == 'COMPLETED') return 'تم التوصيل';
    if (status == 'CANCELLED') {
      if (returnedAt != null) return 'ملغاة، تم إرجاعها للراسل';
      return pickupStatus == 'PICKED_UP'
          ? 'ملغاة، في انتظار الإرجاع للراسل'
          : 'ملغاة';
    }
    if (status != 'PENDING') return 'حالة غير مدعومة';
    return switch (pickupStatus) {
      'UNDECIDED' => 'في انتظار قرار الاستلام',
      'PICKED_UP' => 'تم الاستلام، في انتظار التوصيل',
      null => 'في انتظار التوصيل',
      _ => 'حالة استلام غير مدعومة',
    };
  }

  factory ShipmentOutcome.fromJson(Map<String, dynamic> json) =>
      ShipmentOutcome(
        pickupStatus: json['pickupStatus'] as String?,
        pickupDecidedAt: DateTime.tryParse('${json['pickupDecidedAt']}'),
        cancelReason: json['cancelReason'] as String?,
        cancelNote: json['cancelNote'] as String?,
        cancelledAt: DateTime.tryParse('${json['cancelledAt']}'),
        returnedAt: DateTime.tryParse('${json['returnedAt']}'),
      );

  Map<String, dynamic> toJson() => {
    'pickupStatus': pickupStatus,
    'pickupDecidedAt': pickupDecidedAt?.toIso8601String(),
    'cancelReason': cancelReason,
    'cancelNote': cancelNote,
    'cancelledAt': cancelledAt?.toIso8601String(),
    'returnedAt': returnedAt?.toIso8601String(),
  };

  @override
  List<Object?> get props => [
    pickupStatus,
    pickupDecidedAt,
    cancelReason,
    cancelNote,
    cancelledAt,
    returnedAt,
  ];
}
