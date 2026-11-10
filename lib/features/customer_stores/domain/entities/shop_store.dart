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

  const ShopStore({
    required this.id,
    required this.category,
    required this.name,
    this.whatsappNumber,
  });

  @override
  List<Object?> get props => [id, category, name, whatsappNumber];
}
