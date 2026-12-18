import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/models/shipment_workflow.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../driver_home/domain/entities/captain_order_entity.dart';
import '../../../driver_home/presentation/cubit/driver_session_cubit.dart';
import '../../../driver_home/presentation/cubit/driver_session_state.dart';
import 'order_location_map_button.dart';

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

  Future<void> _finishPickup(BuildContext context) async {
    final cubit = context.read<DriverSessionCubit>();
    final identity = cubit.deliveryIdentity;
    final pickupRevision = cubit.state
        .findActiveOrder(order.id)
        ?.workflow
        .pickupRevision;
    final confirmed = await AppDialog.confirm(
      context,
      title: 'تأكيد إنهاء الاستلام',
      message:
          'سيتم تثبيت قرارات الاستلام ولا يمكن تعديلها بعدها. إذا رفضت كل الشحنات سيُلغى الطلب برسوم صفر. هل تريد المتابعة؟',
      primaryLabel: 'تأكيد والخروج للتوصيل',
      secondaryLabel: 'تراجع',
    );
    if (confirmed != true ||
        !context.mounted ||
        cubit.deliveryIdentity != identity) {
      return;
    }
    if (cubit.state.findActiveOrder(order.id)?.workflow.pickupRevision !=
        pickupRevision) {
      AppSnackbar.error(
        context,
        'تغيرت قرارات الاستلام. راجع الشحنات وأكد من جديد.',
      );
      return;
    }
    await cubit.updateShipmentWorkflow(order.id, ShipmentAction.finalizePickup);
  }

  Future<void> _cancel(BuildContext context, CaptainShipment shipment) async {
    final cubit = context.read<DriverSessionCubit>();
    final identity = cubit.deliveryIdentity;
    String? reason;
    final form = GlobalKey<FormState>();
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (dialogContext) => StatefulBuilder(
        builder: (context, setState) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            scrollable: true,
            title: Text('إلغاء توصيل ${shipment.label}'),
            content: Form(
              key: form,
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'تبقى رسوم الشحنة، ويجب إرجاعها إلى الراسل قبل إنهاء الطلب.',
                  ),
                  const SizedBox(height: 12),
                  DropdownButtonFormField<String>(
                    isExpanded: true,
                    itemHeight: null,
                    decoration: const InputDecoration(labelText: 'سبب الإلغاء'),
                    items: shipmentCancelReasons.entries
                        .where((entry) => entry.key != 'OTHER')
                        .map(
                          (entry) => DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.value),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => setState(() => reason = value),
                    validator: (value) =>
                        value == null ? 'اختر سبب الإلغاء' : null,
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: OutlinedButton(
                          onPressed: () => Navigator.pop(dialogContext, false),
                          child: const Text('تراجع'),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: ElevatedButton(
                          onPressed: () {
                            if (form.currentState!.validate()) {
                              Navigator.pop(dialogContext, true);
                            }
                          },
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.error,
                            foregroundColor: AppColors.white,
                          ),
                          child: const Text('تأكيد'),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
    if (confirmed != true ||
        !context.mounted ||
        cubit.deliveryIdentity != identity) {
      return;
    }
    await cubit.updateShipmentWorkflow(
      order.id,
      ShipmentAction.cancel,
      shipmentId: shipment.id,
      reason: reason,
    );
  }

  Widget _field(
    String label,
    String? value, {
    bool phone = false,
    bool inline = false,
  }) => Padding(
    padding: const EdgeInsets.only(top: 10),
    child: inline
        ? Row(
            children: [
              Expanded(
                child: Text.rich(
                  TextSpan(
                    children: [
                      TextSpan(
                        text: '$label: ',
                        style: const TextStyle(color: AppColors.textSecondary),
                      ),
                      if (phone && value != null && value.trim().isNotEmpty)
                        WidgetSpan(
                          alignment: PlaceholderAlignment.middle,
                          child: Text(value, textDirection: TextDirection.ltr),
                        )
                      else
                        TextSpan(
                          text: value == null || value.trim().isEmpty
                              ? 'غير محدد'
                              : value,
                        ),
                    ],
                  ),
                ),
              ),
              if (phone && value != null && value.trim().isNotEmpty)
                IconButton(
                  tooltip: 'اتصال بالمستلم',
                  onPressed: () => launchUrl(Uri(scheme: 'tel', path: value)),
                  color: AppColors.primaryDark,
                  icon: const Icon(Icons.call_outlined),
                ),
            ],
          )
        : Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text(
                label,
                style: const TextStyle(color: AppColors.textSecondary),
              ),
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
                Text(
                  value == null || value.trim().isEmpty ? 'غير محدد' : value,
                ),
            ],
          ),
  );

  Widget _card({
    Key? key,
    Color? borderColor,
    required List<Widget> children,
  }) => Container(
    key: key,
    margin: const EdgeInsets.only(bottom: 16),
    padding: const EdgeInsets.all(16),
    decoration: BoxDecoration(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(12),
      border: Border.all(
        color: borderColor ?? AppColors.inactive,
        width: borderColor == null ? 1 : 2,
      ),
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
    final isActive = state.isOrderActive(order.id) && order.isInProgress;
    final busy = state is DriverSessionReady && state.isDelivering;
    final isPickup = order.workflow.isV2 && order.workflow.phase == 'PICKUP';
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
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppColors.primaryLightTint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.inventory_2_outlined,
                      color: AppColors.primaryDark,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          order.formattedOrderId,
                          style: const TextStyle(
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryDark,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'شحن داخلي',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!order.workflow.isLegacy) ...[
                      Text(
                        order.workflow.label,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryDark,
                        ),
                      ),
                      const SizedBox(height: 8),
                    ],
                    Wrap(
                      spacing: 20,
                      runSpacing: 8,
                      children: [
                        Text(
                          'عدد الشحنات: ${CaptainShipment.arabicNumber(order.shipments.length)}',
                        ),
                        Text('المركبة: ${order.vehicleLabel}'),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              const Text(
                'بيانات الراسل والاستلام',
                style: TextStyle(fontWeight: FontWeight.bold),
              ),
              _field('اسم الراسل', order.senderName, inline: true),
              _field('رقم الراسل', order.senderPhone, phone: true),
              _field('عنوان الاستلام', order.senderAddress, inline: true),
              if (order.orderLocation != null) ...[
                const SizedBox(height: 12),
                OrderLocationMapButton(location: order.orderLocation!),
              ],
              if (order.status == 'CANCELLED')
                _field('حالة الطلب', 'ملغي دون استلام شحنات'),
              if (order.workflow.phase == 'RETURNS') ...[
                _field('الإرجاع إلى الراسل الأصلي', order.senderName),
                _field('عنوان الإرجاع الأصلي', order.senderAddress),
                const Text(
                  'يبقى الطلب نشطاً حتى تأكيد إرجاع الشحنات الملغاة للراسل.',
                ),
              ],
              if (!isPickup) ...[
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
            ],
          ),
          for (final shipment in order.numberedShipments)
            _card(
              key: ValueKey('captain-shipment-${shipment.id}'),
              borderColor: shipment.status == 'CANCELLED'
                  ? AppColors.error
                  : order.workflow.isV2
                  ? switch (shipment.outcome.pickupStatus) {
                      'PICKED_UP' => AppColors.primaryDark,
                      'REJECTED' => AppColors.error,
                      _ => null,
                    }
                  : null,
              children: [
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        shipment.label,
                        style: const TextStyle(
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ),
                    if (isActive &&
                        order.workflow.isV2 &&
                        order.workflow.phase == 'PICKUP' &&
                        [
                          'UNDECIDED',
                          'PICKED_UP',
                          'REJECTED',
                        ].contains(shipment.outcome.pickupStatus))
                      Flexible(
                        flex: 2,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(start: 16),
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: shipment.outcome.pickupStatus == 'REJECTED'
                                ? OutlinedButton(
                                    onPressed: busy
                                        ? null
                                        : () => context
                                            .read<DriverSessionCubit>()
                                            .updateShipmentWorkflow(
                                              order.id,
                                              ShipmentAction.pickup,
                                              shipmentId: shipment.id,
                                              pickupStatus: 'PICKED_UP',
                                            ),
                                    style: OutlinedButton.styleFrom(
                                      foregroundColor: AppColors.primaryDark,
                                      minimumSize: const Size(48, 48),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 8,
                                      ),
                                      textStyle: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    child: const Text(
                                      'تراجع',
                                      textAlign: TextAlign.center,
                                    ),
                                  )
                                : ElevatedButton(
                                    onPressed: busy
                                        ? null
                                        : () => context
                                            .read<DriverSessionCubit>()
                                            .updateShipmentWorkflow(
                                              order.id,
                                              ShipmentAction.pickup,
                                              shipmentId: shipment.id,
                                              pickupStatus: 'REJECTED',
                                            ),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: AppColors.error,
                                      foregroundColor: AppColors.white,
                                      minimumSize: const Size(48, 48),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 12,
                                        vertical: 8,
                                      ),
                                      textStyle: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    child: const Text(
                                      'رفض',
                                      textAlign: TextAlign.center,
                                    ),
                                  ),
                          ),
                        ),
                      ),
                    if (isActive && order.canDeliverShipment(shipment))
                      Flexible(
                        flex: 2,
                        child: Padding(
                          padding: const EdgeInsetsDirectional.only(start: 16),
                          child: Align(
                            alignment: AlignmentDirectional.centerEnd,
                            child: Wrap(
                              alignment: WrapAlignment.end,
                              spacing: 16,
                              runSpacing: 12,
                              children: [
                                for (final confirm in [
                                  true,
                                  if (order.workflow.isV2) false,
                                ])
                                  ElevatedButton(
                                    onPressed: busy
                                        ? null
                                        : () => confirm
                                              ? _confirm(context, shipment)
                                              : _cancel(context, shipment),
                                    style: ElevatedButton.styleFrom(
                                      backgroundColor: confirm
                                          ? AppColors.primaryDark
                                          : AppColors.error,
                                      foregroundColor: AppColors.white,
                                      minimumSize: const Size(48, 48),
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 6,
                                        vertical: 8,
                                      ),
                                      textStyle: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 12,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                    child:
                                        confirm &&
                                            busy &&
                                            state.deliveringShipmentId ==
                                                shipment.id
                                        ? const SizedBox(
                                            width: 20,
                                            height: 20,
                                            child: CircularProgressIndicator(
                                              strokeWidth: 2,
                                            ),
                                          )
                                        : Text(
                                            confirm ? 'تم' : 'إلغاء',
                                            textAlign: TextAlign.center,
                                          ),
                                  ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                _field('اسم المستلم', shipment.receiverName, inline: true),
                if (!isPickup)
                  _field(
                    'رقم المستلم',
                    shipment.receiverPhone,
                    phone: true,
                    inline: true,
                  ),
                _field('العنوان', shipment.receiverAddress, inline: true),
                _field('الوصف', shipment.notes, inline: true),
                _field(
                  'مبلغ التحصيل',
                  '${shipment.collectedPrice} ج.م',
                  inline: true,
                ),
                _field(
                  'حالة الشحنة',
                  shipment.outcome.label(
                    shipment.status,
                    workflow: order.workflow,
                    parentStatus: order.status,
                  ),
                ),
                if (shipment.outcome.cancelReason != null)
                  _field(
                    'سبب الإلغاء',
                    shipmentCancelReasons[shipment.outcome.cancelReason] ??
                        'غير معروف',
                  ),
                if (shipment.outcome.cancelNote != null)
                  _field('ملاحظة الإلغاء', shipment.outcome.cancelNote),
              ],
            ),
          if (isActive &&
              order.workflow.isV2 &&
              order.workflow.phase == 'PICKUP') ...[
            const Text(
              'يمكن تعديل قرارات الاستلام حتى تأكيد الخروج للتوصيل. السعر النهائي يحدده الخادم.',
            ),
            const SizedBox(height: 12),
            ElevatedButton(
              onPressed: busy || !order.canFinalizePickup
                  ? null
                  : () => _finishPickup(context),
              child: const Text(
                'تأكيد والخروج للتوصيل',
                textAlign: TextAlign.center,
              ),
            ),
          ],
          if (isActive &&
              order.workflow.isV2 &&
              order.workflow.phase == 'RETURNS')
            ElevatedButton(
              onPressed: busy
                  ? null
                  : () => context.push(
                      '/driver/order_details/${order.id}/complete',
                    ),
              child: const Text('تم', textAlign: TextAlign.center),
            ),
        ],
      ),
    );
  }
}
