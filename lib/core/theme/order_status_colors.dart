import 'package:flutter/material.dart';
import 'app_colors.dart';
import '../../features/customer_history/domain/entities/history_order.dart';

/// The 5 statuses an order can be in, in display order — matches the labels
/// `order_status_mapper.dart` produces for
/// PENDING/IN_PROGRESS/IN_OFFICE/COMPLETED/CANCELLED. IN_OFFICE only applies
/// to external shipping orders.
const kOrderStatusLabels = ['قيد الإنتظار', 'قيد التنفيذ', 'في المكتب', 'اكتمل', 'ملغي'];

/// Status color for an order card/chip — yellow while pending, darker green
/// while in progress or at the office awaiting final delivery, green once
/// completed, red if cancelled. Unrecognized labels fall back to
/// [fallbackIsActive].
Color orderStatusColorForLabel(String status, {bool fallbackIsActive = false}) {
  switch (status) {
    case 'قيد الإنتظار':
      return AppColors.warning;
    case 'قيد التنفيذ':
    case 'في المكتب':
      return AppColors.primaryDark;
    case 'اكتمل':
      return AppColors.primary;
    case 'ملغي':
      return AppColors.error;
    default:
      return fallbackIsActive ? AppColors.primaryDark : AppColors.textSecondary;
  }
}

Color orderStatusColor(HistoryOrder order) =>
    orderStatusColorForLabel(order.status, fallbackIsActive: order.isActive);

/// Readable labels without changing the existing status fills or accents.
Color statusLabelColor(Color accent) => switch (accent) {
  AppColors.primary || AppColors.success => AppColors.primaryDark,
  AppColors.warning || AppColors.busy => AppColors.textSecondary,
  AppColors.error => AppColors.errorDark,
  _ => accent,
};
