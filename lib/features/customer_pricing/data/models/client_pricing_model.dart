import '../../domain/entities/client_pricing.dart';
import '../../../../core/models/internal_shipment.dart';

class ClientPricingModel {
  final List<ShopPricingTier> shopping;
  final ShippingPrice? internal;
  final List<ShippingRoute> external;

  const ClientPricingModel({required this.shopping, required this.internal, required this.external});

  factory ClientPricingModel.fromJson(Map<String, dynamic> json) {
    final shoppingJson = json['shopping'] as List;
    final internalJson = json['internal'] as List;
    final externalJson = json['external'] as List;

    return ClientPricingModel(
      shopping: shoppingJson
          .map(
            (e) => ShopPricingTier(
              shopCount: e['shopCount'] as int,
              deliveryCost: double.parse(e['deliveryCost'] as String),
            ),
          )
          .toList(),
      internal: internalJson.length != 1
          ? null
          : ShippingPrice(
              deliveryCost: double.parse(internalJson.first['deliveryCost'] as String),
              deliveryCostCents: moneyCents(internalJson.first['deliveryCost'] as String),
            ),
      external: externalJson
          .map(
            (e) => ShippingRoute(
              from: e['from'] as String,
              to: e['to'] as String,
              deliveryCost: double.parse(e['deliveryCost'] as String),
            ),
          )
          .toList(),
    );
  }

  ClientPricing toEntity() => ClientPricing(shopping: shopping, internal: internal, external: external);
}
