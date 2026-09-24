import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/features/customer_history/domain/entities/remote_order_summary.dart';

void main() {
  test('toJson then fromJson round-trips an equal entity', () {
    final original = RemoteOrderSummary(
      id: 1,
      formattedOrderId: '#SHP-1',
      type: 'SHIPPING',
      status: 'PENDING',
      deliveryCost: 35.5,
      address: null,
      from: 'بيلا',
      to: 'الجرايدة',
      receiverPhone: '01000000000',
      receiverName: 'محمد',
      notes: 'ملاحظة',
      createdAt: DateTime.utc(2026, 8, 11, 10, 30),
    );

    final decoded = RemoteOrderSummary.fromJson(original.toJson());

    expect(decoded, original);
  });
}
