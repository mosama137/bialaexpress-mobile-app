import 'package:equatable/equatable.dart';

class CaptainStatsPeriod extends Equatable {
  final String period; // 'today' | 'yesterday' | 'this_week'
  final int totalOrders;
  final double totalDeliveryCost;

  const CaptainStatsPeriod({
    required this.period,
    required this.totalOrders,
    required this.totalDeliveryCost,
  });

  String get label => switch (period) {
    'today' => 'اليوم',
    'yesterday' => 'أمس',
    'this_week' => 'هذا الأسبوع',
    _ => period,
  };

  Map<String, dynamic> toJson() => {
    'period': period,
    'totalOrders': totalOrders,
    'totalDeliveryCost': totalDeliveryCost,
  };

  factory CaptainStatsPeriod.fromJson(Map<String, dynamic> json) => CaptainStatsPeriod(
    period: json['period'] as String,
    totalOrders: json['totalOrders'] as int,
    totalDeliveryCost: (json['totalDeliveryCost'] as num).toDouble(),
  );

  @override
  List<Object?> get props => [period, totalOrders, totalDeliveryCost];
}
