import 'order_summary_model.dart';

class OrderListResponseModel {
  final List<OrderSummaryModel> orders;
  final int totalPages;

  const OrderListResponseModel({required this.orders, required this.totalPages});

  factory OrderListResponseModel.fromJson(Map<String, dynamic> json) {
    final ordersJson = json['orders'] as List;
    final pagination = json['pagination'] as Map<String, dynamic>;
    return OrderListResponseModel(
      orders: ordersJson.map((o) => OrderSummaryModel.fromJson(o as Map<String, dynamic>)).toList(),
      totalPages: pagination['totalPages'] as int,
    );
  }
}
