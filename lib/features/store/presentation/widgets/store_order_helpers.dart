import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../data/models/store_models.dart';

/// Returns `(label, color, icon)` for a store order's current display status.
(String, Color, IconData) storeOrderStatusMeta(StoreOrderModel order) {
  if (order.isCancelled) {
    return ('ملغي', AppColors.error, Icons.cancel_outlined);
  }
  if (order.isCompleted) {
    return ('مكتمل', AppColors.primaryDark, Icons.verified_rounded);
  }
  if (order.isPickedUp) {
    return ('مع الكابتن', AppColors.primaryDark, Icons.delivery_dining_rounded);
  }
  if (order.isPrepared) {
    return ('جاهز للاستلام', AppColors.success, Icons.check_circle_rounded);
  }
  if (order.orderStatus == 'IN_PROGRESS') {
    return ('قيد التجهيز', AppColors.busy, Icons.local_fire_department_rounded);
  }
  return ('طلب جديد', AppColors.busy, Icons.notifications_active_rounded);
}

String formatStoreDateTime(DateTime? dt) {
  if (dt == null) return '';
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  final dd = dt.day.toString().padLeft(2, '0');
  final mo = dt.month.toString().padLeft(2, '0');
  return '$dd/$mo • $hh:$mm';
}

String formatStoreRelativeTime(DateTime? dt) {
  if (dt == null) return '';
  final diff = DateTime.now().difference(dt);
  if (diff.isNegative || diff.inMinutes < 1) return 'الآن';
  if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} د';
  if (diff.inHours < 24) return 'منذ ${diff.inHours} س';
  if (diff.inDays < 7) return 'منذ ${diff.inDays} يوم';
  return formatStoreDateTime(dt);
}

String formatStoreTime(DateTime dt) {
  final hh = dt.hour.toString().padLeft(2, '0');
  final mm = dt.minute.toString().padLeft(2, '0');
  return '$hh:$mm';
}
