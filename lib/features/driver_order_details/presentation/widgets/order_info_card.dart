import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../driver_home/domain/entities/captain_order_entity.dart';
import 'order_location_map_button.dart';

/// Order id/cost/type/status + receiver name/phone/notes — shared between
/// the active-order details page and the delivery-completion page.
class OrderInfoCard extends StatelessWidget {
  final CaptainOrderEntity order;

  const OrderInfoCard({super.key, required this.order});

  static bool _hasValue(String? value) =>
      value != null && value.trim().isNotEmpty && value.trim() != '-';

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.symmetric(horizontal: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.inactive, width: 1),
      ),
      child: Column(
        children: [
          _buildInfoRow('رقم الطلب', order.formattedOrderId),
          const Divider(height: 24, color: AppColors.inactive),
          _buildInfoRow(
            'سعر التوصيل',
            '${order.deliveryCost.toStringAsFixed(2)} ج.م',
            isHighlight: true,
          ),
          const Divider(height: 24, color: AppColors.inactive),
          _buildInfoRow(
            'نوع الطلب',
            order.type == CaptainOrderType.shopping ? 'طلبات الكشك' : 'شحنة',
          ),
          const Divider(height: 24, color: AppColors.inactive),
          _buildInfoRow(
            'حالة الطلب',
            order.isInProgress ? 'قيد التوصيل' : 'قيد الانتظار',
          ),
          if (_hasValue(order.senderName)) ...[
            const Divider(height: 24, color: AppColors.inactive),
            _buildInfoRow('اسم الراسل', order.senderName!),
          ],
          if (_hasValue(order.senderPhone)) ...[
            const Divider(height: 24, color: AppColors.inactive),
            _buildInfoRow(
              'رقم هاتف الراسل',
              order.senderPhone!,
              isLtr: true,
              callPhoneNumber: order.senderPhone!,
            ),
          ],
          if (_hasValue(order.senderAddress)) ...[
            const Divider(height: 24, color: AppColors.inactive),
            _buildInfoRow(
              'عنوان الراسل',
              order.senderAddress!,
              fullWidth: true,
            ),
          ],
          if (_hasValue(order.receiverName)) ...[
            const Divider(height: 24, color: AppColors.inactive),
            _buildInfoRow('اسم المستلم', order.receiverName),
          ],
          if (_hasValue(order.receiverPhone)) ...[
            const Divider(height: 24, color: AppColors.inactive),
            _buildInfoRow(
              'رقم هاتف المستلم',
              order.receiverPhone,
              isLtr: true,
              callPhoneNumber: order.receiverPhone,
            ),
          ],
          if (_hasValue(order.address)) ...[
            const Divider(height: 24, color: AppColors.inactive),
            _buildInfoRow('عنوان المستلم', order.address!, fullWidth: true),
          ],
          if (order.isInProgress && order.orderLocation != null) ...[
            const Divider(height: 24, color: AppColors.inactive),
            OrderLocationMapButton(location: order.orderLocation!),
          ],
          if (_hasValue(order.notes)) ...[
            const Divider(height: 24, color: AppColors.inactive),
            _buildInfoRow('ملاحظات', order.notes!, fullWidth: true),
          ],
        ],
      ),
    );
  }

  static Future<void> _call(String phoneNumber) =>
      launchUrl(Uri(scheme: 'tel', path: phoneNumber));

  static final _arabicRegex = RegExp(r'[؀-ۿ]');
  static bool _looksArabic(String value) => _arabicRegex.hasMatch(value);

  Widget _buildInfoRow(
    String title,
    String value, {
    bool isLtr = false,
    bool isHighlight = false,
    String? callPhoneNumber,
    bool fullWidth = false,
  }) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final stacked =
            fullWidth ||
            constraints.maxWidth < 420 ||
            MediaQuery.textScalerOf(context).scale(14) > 20;
        final label = Text(
          title,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 14,
            color: AppColors.textSecondary,
          ),
        );
        final content = Row(
          children: [
            Expanded(
              child: Text(
                value,
                textAlign: stacked ? TextAlign.start : TextAlign.left,
                textDirection: isLtr || (fullWidth && !_looksArabic(value))
                    ? TextDirection.ltr
                    : TextDirection.rtl,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: isHighlight ? 18 : 14,
                  fontWeight: FontWeight.bold,
                  color: isHighlight
                      ? AppColors.primaryDark
                      : AppColors.textPrimary,
                ),
              ),
            ),
            if (callPhoneNumber != null) ...[
              const SizedBox(width: 6),
              IconButton(
                tooltip: 'اتصال',
                onPressed: () => _call(callPhoneNumber),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                style: IconButton.styleFrom(
                  backgroundColor: AppColors.primaryGlow,
                ),
                icon: const Icon(
                  Icons.call_rounded,
                  color: AppColors.primaryDark,
                  size: 20,
                ),
              ),
            ],
          ],
        );
        if (stacked) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [label, const SizedBox(height: 6), content],
          );
        }
        return ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 32),
          child: Row(
            children: [
              Flexible(child: label),
              const SizedBox(width: 12),
              Expanded(child: content),
            ],
          ),
        );
      },
    );
  }
}
