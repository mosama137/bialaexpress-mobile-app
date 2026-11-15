import 'package:equatable/equatable.dart';

/// An admin-managed store name for one shop category — shown to the customer
/// as a mandatory picker on the item-entry screen.
class ShopStore extends Equatable {
  final int id;

  /// Backend category key: 'SUPERMARKET' | 'RESTAURANT' | 'PHARMACY' |
  /// 'VEGETABLES' | 'NUTS' | 'BAKERY' | 'DAIRY' | 'CARE'.
  final String category;
  final String name;
  final String? whatsappNumber;

  /// Whether the store is currently open for the customer. Computed by the API
  /// (Africa/Cairo) and used to show the green/red dot and disable closed
  /// stores in the picker. Defaults to true for the captain endpoint, which
  /// does not return this field.
  final bool isOpen;
  final String? imgUrl;
  final String? openTime;
  final String? closeTime;

  const ShopStore({
    required this.id,
    required this.category,
    required this.name,
    this.whatsappNumber,
    this.isOpen = true,
    this.imgUrl,
    this.openTime,
    this.closeTime,
  });

  @override
  List<Object?> get props => [
        id,
        category,
        name,
        whatsappNumber,
        isOpen,
        imgUrl,
        openTime,
        closeTime,
      ];
}
