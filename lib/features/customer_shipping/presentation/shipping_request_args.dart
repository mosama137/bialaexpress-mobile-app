/// Which side of the shipment the signed-in customer is on.
enum ShippingPartyRole { sender, receiver }

/// Typed navigation payload for the shipping wizard.
class ShippingRequestArgs {
  final bool isOutside;
  final ShippingPartyRole role;
  final bool storeMode;

  const ShippingRequestArgs({
    required this.isOutside,
    this.role = ShippingPartyRole.sender,
    this.storeMode = false,
  });

  bool get isReceiver => role == ShippingPartyRole.receiver;
}
