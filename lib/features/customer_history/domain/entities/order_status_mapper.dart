class OrderStatusInfo {
  final String label;
  final bool isActive;
  final bool canCancel;
  const OrderStatusInfo(this.label, this.isActive, {this.canCancel = false});
}

const orderStatuses = {
  'PENDING': OrderStatusInfo('قيد الإنتظار', true, canCancel: true),
  'IN_PROGRESS': OrderStatusInfo('قيد التنفيذ', true),
  // External shipping only: the captain has dropped the order off at the
  // office and it's now waiting for admin to confirm final delivery.
  'IN_OFFICE': OrderStatusInfo('في المكتب', true),
  'COMPLETED': OrderStatusInfo('اكتمل', false),
  'CANCELLED': OrderStatusInfo('ملغي', false),
};

/// Unknown backend statuses fall back to showing the raw string rather than guessing.
OrderStatusInfo mapOrderStatus(String raw) =>
    orderStatuses[raw] ?? OrderStatusInfo(raw, false);
