import '../../domain/entities/client_pricing.dart';
import '../../../../core/models/internal_shipment.dart';

class ClientPricingModel {
  final String? serviceAreaId;
  final String? serviceAreaName;
  final bool serviceUnavailable;
  final String? message;
  final List<ShopPricingTier> shopping;
  final ShippingPrice? internal;
  final List<ShippingRoute> external;

  const ClientPricingModel({
    this.serviceAreaId,
    this.serviceAreaName,
    this.serviceUnavailable = false,
    this.message,
    required this.shopping,
    required this.internal,
    required this.external,
  });

  factory ClientPricingModel.fromJson(Map<String, dynamic> json) {
    final shoppingJson = json['shopping'] as List? ?? const [];
    final internalJson = json['internal'] as List? ?? const [];
    final externalJson = json['external'] as List? ?? const [];

    return ClientPricingModel(
      serviceAreaId: json['serviceAreaId']?.toString(),
      serviceAreaName: json['serviceAreaName']?.toString(),
      serviceUnavailable: json['serviceUnavailable'] as bool? ?? false,
      message: json['message']?.toString(),
      shopping: shoppingJson
          .map(
            (e) => ShopPricingTier(
              shopCount: e['shopCount'] as int,
              deliveryCost: double.parse(e['deliveryCost'].toString()),
            ),
          )
          .toList(),
      internal: internalJson.length != 1
          ? null
          : ShippingPrice(
              deliveryCost: double.parse(internalJson.first['deliveryCost'].toString()),
              deliveryCostCents: moneyCents(internalJson.first['deliveryCost'].toString()),
            ),
      external: externalJson
          .map(
            (e) => ShippingRoute(
              from: e['from'] as String,
              to: e['to'] as String,
              deliveryCost: double.parse(e['deliveryCost'].toString()),
            ),
          )
          .toList(),
    );
  }

  factory ClientPricingModel.fromEntity(ClientPricing entity) => ClientPricingModel(
    serviceAreaId: entity.serviceAreaId,
    serviceAreaName: entity.serviceAreaName,
    serviceUnavailable: entity.serviceUnavailable,
    message: entity.message,
    shopping: entity.shopping,
    internal: entity.internal,
    external: entity.external,
  );

  Map<String, dynamic> toJson() => {
    'serviceAreaId': serviceAreaId,
    'serviceAreaName': serviceAreaName,
    'serviceUnavailable': serviceUnavailable,
    'message': message,
    'shopping': shopping
        .map(
          (tier) => {
            'shopCount': tier.shopCount,
            'deliveryCost': tier.deliveryCost.toString(),
          },
        )
        .toList(),
    'internal': internal == null
        ? const <Map<String, dynamic>>[]
        : [
            {'deliveryCost': internal!.deliveryCost.toString()},
          ],
    'external': external
        .map(
          (route) => {
            'from': route.from,
            'to': route.to,
            'deliveryCost': route.deliveryCost.toString(),
          },
        )
        .toList(),
  };

  ClientPricing toEntity() => ClientPricing(
    serviceAreaId: serviceAreaId,
    serviceAreaName: serviceAreaName,
    serviceUnavailable: serviceUnavailable,
    message: message,
    shopping: shopping,
    internal: internal,
    external: external,
  );
}
