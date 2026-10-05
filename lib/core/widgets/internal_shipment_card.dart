import 'package:flutter/material.dart';
import '../models/internal_shipment.dart';
import '../theme/app_colors.dart';
import 'section_card.dart';

const shipmentReminderTitle = 'رقّم شحناتك قبل وصول الكابتن';
const shipmentReminderText =
    'اكتب على كل شحنة رقمها الموضح في الطلب: الشحنة ١، الشحنة ٢… وجهّزها للاستلام قبل ما الكابتن يوصل، عشان كل شحنة توصل للمستلم الصحيح.';

class ShipmentNumberingReminder extends StatelessWidget {
  const ShipmentNumberingReminder({super.key});

  @override
  Widget build(BuildContext context) => SectionCard(
    title: shipmentReminderTitle,
    icon: Icons.edit_note_rounded,
    children: const [
      Text(shipmentReminderText, style: TextStyle(fontFamily: 'Cairo')),
    ],
  );
}

/// Uses the persisted sequence, never the delivery order or list position.
class InternalShipmentCard extends StatelessWidget {
  final InternalShipment shipment;
  final bool compact;
  final Widget? action;
  const InternalShipmentCard({
    super.key,
    required this.shipment,
    this.compact = false,
    this.action,
  });

  @override
  Widget build(BuildContext context) => SectionCard(
    title: 'الشحنة ${shipmentNumber(shipment.sequence)}',
    icon: Icons.inventory_2_outlined,
    children: [
      Text(
        shipment.isCompleted ? 'تم التوصيل' : 'في انتظار التوصيل',
        style: TextStyle(
          fontFamily: 'Cairo',
          color: shipment.isCompleted
              ? AppColors.primaryDark
              : AppColors.textSecondary,
        ),
      ),
      Text(
        shipment.receiverName,
        style: const TextStyle(
          fontFamily: 'Cairo',
          fontWeight: FontWeight.bold,
        ),
      ),
      if (!compact) ...[
        Text(shipment.receiverPhone, textDirection: TextDirection.ltr),
        Text(
          shipment.receiverAddress,
          style: const TextStyle(fontFamily: 'Cairo'),
        ),
        Text(shipment.notes, style: const TextStyle(fontFamily: 'Cairo')),
      ],
      Text(
        'التحصيل: ${shipment.collectedPrice} ج.م',
        style: const TextStyle(fontFamily: 'Cairo'),
      ),
      ?action,
    ],
  );
}
