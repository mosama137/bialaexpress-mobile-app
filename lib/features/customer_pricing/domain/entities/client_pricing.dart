import 'package:equatable/equatable.dart';

class ShopPricingTier extends Equatable {
  final int shopCount;
  final double deliveryCost;
  const ShopPricingTier({required this.shopCount, required this.deliveryCost});
  @override
  List<Object?> get props => [shopCount, deliveryCost];
}

class ShippingPrice extends Equatable {
  final double deliveryCost;
  final int? deliveryCostCents;
  const ShippingPrice({required this.deliveryCost, this.deliveryCostCents});
  @override
  List<Object?> get props => [deliveryCost, deliveryCostCents];
}

class ShippingRoute extends Equatable {
  final String from;
  final String to;
  final double deliveryCost;
  const ShippingRoute({required this.from, required this.to, required this.deliveryCost});
  @override
  List<Object?> get props => [from, to, deliveryCost];
}

class ClientPricing extends Equatable {
  final String? serviceAreaId;
  final String? serviceAreaName;
  final bool serviceUnavailable;
  final String? message;
  final List<ShopPricingTier> shopping;
  final ShippingPrice? internal; // DB per-area singleton — null when unseeded
  final List<ShippingRoute> external;

  const ClientPricing({
    this.serviceAreaId,
    this.serviceAreaName,
    this.serviceUnavailable = false,
    this.message,
    required this.shopping,
    required this.internal,
    required this.external,
  });

  /// Lowest seeded tier that covers `count`; falls back to the highest tier if `count`
  /// exceeds every seeded shopCount. Returns null only when nothing is seeded at all.
  ShopPricingTier? tierForPlaceCount(int count) {
    if (shopping.isEmpty) return null;
    ShopPricingTier? best;
    for (final tier in shopping) {
      if (tier.shopCount >= count && (best == null || tier.shopCount < best.shopCount)) {
        best = tier;
      }
    }
    if (best != null) return best;
    return shopping.reduce((a, b) => a.shopCount >= b.shopCount ? a : b);
  }

  @override
  List<Object?> get props => [
    serviceAreaId,
    serviceAreaName,
    serviceUnavailable,
    message,
    shopping,
    internal,
    external,
  ];
}
