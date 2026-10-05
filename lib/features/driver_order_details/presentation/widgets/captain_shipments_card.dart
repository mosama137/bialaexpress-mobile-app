import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../driver_home/domain/entities/captain_order_entity.dart';
import '../../../driver_home/presentation/cubit/driver_session_cubit.dart';
import '../../../driver_home/presentation/cubit/driver_session_state.dart';

/// Accepted shipment details only. Offers must not instantiate this widget.
class CaptainShipmentsCard extends StatelessWidget {
  final CaptainOrderEntity order;
  final bool showErrors;

  const CaptainShipmentsCard({
    super.key,
    required this.order,
    this.showErrors = true,
  });

  Future<void> _confirm(BuildContext context, CaptainShipment shipment) async {
    final cubit = context.read<DriverSessionCubit>();
    final identity = cubit.deliveryIdentity;
    final confirmed = await AppDialog.confirm(
      context,
      title: 'تأكيد تسليم ${shipment.label}',
      message: 'هل تم تسليم ${shipment.label} إلى ${shipment.receiverName}؟',
      primaryLabel: 'تأكيد التسليم',
      secondaryLabel: 'تراجع',
    );
    if (confirmed != true ||
        !context.mounted ||
        cubit.deliveryIdentity != identity) {
      return;
    }
    await cubit.completeShipment(order.id, shipment.id);
  }

  Widget _field(String label, String? value, {bool phone = false}) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(label, style: const TextStyle(color: AppColors.textSecondary)),
        const SizedBox(height: 4),
        if (phone && value != null && value.isNotEmpty)
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: TextButton.icon(
              onPressed: () => launchUrl(Uri(scheme: 'tel', path: value)),
              icon: const Icon(Icons.call_outlined, size: 18),
              label: Text(value, textDirection: TextDirection.ltr),
            ),
          )
        else
          Text(value == null || value.trim().isEmpty ? 'غير محدد' : value),
      ],
    ),
  );

  Widget _card({Key? key, required List<Widget> children}) => Container(
    key: key,
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(color: AppColors.inactive),
    ),
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: children,
    ),
  );

  @override
  Widget build(BuildContext context) {
    if (order.isPending) {
      return Text(
        'عدد الشحنات: ${CaptainShipment.arabicNumber(order.shipments.length)}\n'
        'المركبة: ${order.vehicleLabel}\n'
        'باقي تفاصيل الطلب تظهر بعد القبول',
      );
    }
    final state = context.watch<DriverSessionCubit>().state;
    final isActive = state.activeOrder?.id == order.id && order.isInProgress;
    final busy = state is DriverSessionReady && state.isDelivering;
    return BlocListener<DriverSessionCubit, DriverSessionState>(
      listenWhen: (previous, current) =>
          showErrors &&
          current is DriverSessionReady &&
          current.snackbarMessage != null &&
          (previous is! DriverSessionReady ||
              previous.snackbarToken != current.snackbarToken),
      listener: (context, state) => AppSnackbar.error(
        context,
        (state as DriverSessionReady).snackbarMessage!,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _card(
            children: [
              Text(
                order.formattedOrderId,
                style: const TextStyle(fontWeight: FontWeight.bold),
              ),
              _field('المركبة', order.vehicleLabel),
              _field('اسم الراسل', order.senderName),
              _field('رقم الراسل', order.senderPhone, phone: true),
              _field('عنوان الاستلام', order.senderAddress),
              _field(
                'سعر التوصيل',
                '${order.deliveryCost.toStringAsFixed(2)} ج.م',
              ),
              const SizedBox(height: 16),
              Text(
                order.shipmentProgress,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryDark,
                ),
              ),
              const SizedBox(height: 8),
              LinearProgressIndicator(
                value: order.deliveredShipmentCount / order.shipments.length,
                color: AppColors.primaryDark,
                backgroundColor: AppColors.primaryGlow,
              ),
            ],
          ),
          for (final shipment in order.numberedShipments)
            _card(
              key: ValueKey('captain-shipment-${shipment.id}'),
              children: [
                Text(
                  shipment.label,
                  style: const TextStyle(
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryDark,
                  ),
                ),
                _field('اسم المستلم', shipment.receiverName),
                _field('رقم المستلم', shipment.receiverPhone, phone: true),
                _field('عنوان المستلم', shipment.receiverAddress),
                _field('وصف الشحنة', shipment.notes),
                _field('مبلغ التحصيل', '${shipment.collectedPrice} ج.م'),
                _field(
                  'حالة الشحنة',
                  shipment.isCompleted ? 'تم التسليم' : 'قيد التوصيل',
                ),
                if (isActive && !shipment.isCompleted) ...[
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: busy ? null : () => _confirm(context, shipment),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.primaryDeep,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 14,
                      ),
                    ),
                    child: busy && state.deliveringShipmentId == shipment.id
                        ? const SizedBox(
                            width: 20,
                            height: 20,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(
                            'تأكيد تسليم ${shipment.label}',
                            textAlign: TextAlign.center,
                          ),
                  ),
                ],
              ],
            ),
        ],
      ),
    );
  }
}
