import '../../domain/entities/captain_stats_entity.dart';

/// Wraps `GET /captain/stats` → `data: {captainId, statsByPeriod: [...]}`.
class CaptainStatsModel {
  static CaptainStatsPeriod fromJson(Map<String, dynamic> json) => CaptainStatsPeriod(
    period: json['period'] as String? ?? '',
    totalOrders: json['totalOrders'] as int? ?? 0,
    totalDeliveryCost: double.tryParse('${json['totalDeliveryCost'] ?? 0}') ?? 0,
  );

  static List<CaptainStatsPeriod> listFromJson(Map<String, dynamic> json) {
    final raw = json['statsByPeriod'];
    if (raw is! List) return const [];
    return raw.whereType<Map<String, dynamic>>().map(fromJson).toList();
  }
}
