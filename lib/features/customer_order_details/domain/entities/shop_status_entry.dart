import 'package:equatable/equatable.dart';

class ShopStatusEntry extends Equatable {
  final int id;
  final String shopName;
  final bool isCompleted; // true: COMPLETED ("تم التجميع"), false: PENDING ("قيد التجميع")

  const ShopStatusEntry({required this.id, required this.shopName, required this.isCompleted});

  factory ShopStatusEntry.fromJson(Map<String, dynamic> json) => ShopStatusEntry(
        id: json['id'] as int,
        shopName: json['shopName'] as String,
        isCompleted: json['status'] == 'COMPLETED',
      );

  @override
  List<Object?> get props => [id, shopName, isCompleted];
}
