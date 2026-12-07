import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/order_status_colors.dart';
import '../../../../core/utils/price_formatter.dart';
import '../../domain/entities/history_order.dart';

/// Reads captain `(name, phone)` from either shipping or shopping details.
(String, String?)? captainOfCustomerOrder(HistoryOrder order) =>
    switch (order.details) {
      ShippingOrderDetails(:final captainName?, :final captainPhone) => (
        captainName,
        captainPhone,
      ),
      ShoppingOrderDetails(:final captainName?, :final captainPhone) => (
        captainName,
        captainPhone,
      ),
      _ => null,
    };

/// Compact, fully tappable customer order card matching the Store order card
/// design language. Used in both [HistoryScreen] and [HomeScreen] recent orders.
class CustomerOrderCard extends StatelessWidget {
  final HistoryOrder order;
  final VoidCallback onTap;

  const CustomerOrderCard({
    super.key,
    required this.order,
    required this.onTap,
  });

  String _typeSummaryLabel() {
    if (order.type == OrderType.shopping) {
      if (order.details case ShoppingOrderDetails(:final places)
          when places.isNotEmpty) {
        final count = places.length;
        return count == 1 ? 'تسوق • متجر' : 'تسوق • $count متاجر';
      }
      return 'طلب تسوق';
    }
    if (order.details case ShippingOrderDetails(:final shipments)
        when shipments.isNotEmpty) {
      final count = shipments.length;
      return count == 1 ? 'شحن • شحنة' : 'شحن • $count شحنات';
    }
    return 'طلب شحن';
  }

  String _formattedPrice() {
    final hasShipments =
        order.details is ShippingOrderDetails &&
        (order.details as ShippingOrderDetails).shipments.isNotEmpty;
    if (hasShipments) {
      return '${order.totalPrice.toStringAsFixed(2)} ج.م';
    }
    return '${formatPriceValue(order.totalPrice.toStringAsFixed(2))} ج.م';
  }

  @override
  Widget build(BuildContext context) {
    final statusColor = orderStatusColor(order);
    final isShipping = order.type == OrderType.shipping;
    final captain = captainOfCustomerOrder(order);
    final captainName = captain?.$1.trim();
    final hasCaptain = captainName != null && captainName.isNotEmpty;

    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(16),
        splashColor: AppColors.primaryGlow,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: order.isActive
                  ? statusColor.withValues(alpha: 0.48)
                  : AppColors.border,
              width: order.isActive ? 1.35 : 1,
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.black.withValues(alpha: 0.035),
                blurRadius: 10,
                offset: const Offset(0, 3),
              ),
            ],
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Row 1: Order type icon + Order ID + Status pill + chevron
              Row(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(
                      isShipping
                          ? Icons.local_shipping_outlined
                          : Icons.storefront_outlined,
                      size: 19,
                      color: statusLabelColor(statusColor),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      order.displayLabel,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 3,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.13),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        order.status,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: statusLabelColor(statusColor),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  const Icon(
                    Icons.chevron_left_rounded,
                    size: 22,
                    color: AppColors.olive,
                  ),
                ],
              ),

              const SizedBox(height: 10),

              // Row 2: Captain summary
              Row(
                children: [
                  const Icon(
                    Icons.delivery_dining_rounded,
                    size: 18,
                    color: AppColors.primaryDark,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      hasCaptain
                          ? 'الكابتن: $captainName'
                          : order.isActive
                          ? 'بانتظار تعيين كابتن للطلب'
                          : 'الكابتن: لم يتم التعيين',
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        fontWeight: hasCaptain
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: hasCaptain
                            ? AppColors.textPrimary
                            : AppColors.olive,
                      ),
                    ),
                  ),
                ],
              ),

              const SizedBox(height: 10),
              const Divider(height: 1, color: AppColors.border),
              const SizedBox(height: 8),

              // Row 3: Compact metadata (type pill + date + delivery price)
              Wrap(
                alignment: WrapAlignment.spaceBetween,
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Wrap(
                    crossAxisAlignment: WrapCrossAlignment.center,
                    spacing: 8,
                    runSpacing: 4,
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primaryFaintTint,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          _typeSummaryLabel(),
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ),
                      Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.schedule_rounded,
                            size: 13,
                            color: AppColors.olive,
                          ),
                          const SizedBox(width: 4),
                          Flexible(
                            child: Text(
                              order.date,
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: AppColors.olive,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                  Text(
                    _formattedPrice(),
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13.5,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
