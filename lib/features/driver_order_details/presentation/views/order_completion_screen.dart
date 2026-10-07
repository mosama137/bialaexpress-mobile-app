import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/models/internal_shipment.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_content.dart';
import '../../../driver_home/presentation/cubit/driver_session_cubit.dart';
import '../../../driver_home/presentation/cubit/driver_session_state.dart';
import '../widgets/order_info_card.dart';
import '../widgets/captain_shipments_card.dart';

/// Shopping delivery confirmation and archived shipment collection summary.
class OrderCompletionScreen extends StatelessWidget {
  final String orderId;

  const OrderCompletionScreen({super.key, required this.orderId});

  Future<void> _confirmDeliver(BuildContext context) async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'تأكيد تسليم الطلب',
      message: 'هل أنت متأكد من إتمام تسليم هذا الطلب للعميل؟',
      primaryLabel: 'تم التسليم',
      secondaryLabel: 'تراجع',
      isDestructive: false,
    );
    if (confirmed != true || !context.mounted) return;
    await context.read<DriverSessionCubit>().completeActiveOrder();
    if (context.mounted) context.go('/driver/home');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: AppBar(
        toolbarHeight: 56 * MediaQuery.textScalerOf(context).scale(20) / 20,
        backgroundColor: AppColors.white,
        elevation: 0,
        centerTitle: true,
        leading: IconButton(
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          icon: const Icon(Icons.arrow_back_ios, color: AppColors.textPrimary),
          onPressed: () => context.pop(),
        ),
        title: const Text(
          'إتمام التسليم',
          maxLines: 2,
          softWrap: true,
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Cairo',
            color: AppColors.textPrimary,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
      body: AppContent(
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: BlocBuilder<DriverSessionCubit, DriverSessionState>(
            builder: (context, state) {
              final order = context.read<DriverSessionCubit>().getOrderById(
                orderId,
              );
              if (order == null) {
                return const SingleChildScrollView(
                  padding: EdgeInsets.all(16),
                  child: Text(
                    'الطلب غير موجود',
                    textAlign: TextAlign.center,
                    style: TextStyle(fontFamily: 'Cairo'),
                  ),
                );
              }

              if (order.hasShipments) {
                if (order.isConfirmedTerminal &&
                    state.activeOrder?.id != order.id &&
                    state.completedOrders.any(
                      (saved) => saved.id == order.id,
                    )) {
                  ({int collection, int delivery, int total})? amounts;
                  try {
                    final collection = order.shipments
                        .where((shipment) => shipment.isCompleted)
                        .fold<int>(
                          0,
                          (sum, shipment) =>
                              sum + moneyCents(shipment.collectedPrice),
                        );
                    final delivery = moneyCents(
                      order.deliveryCost.toStringAsFixed(2),
                    );
                    amounts = (
                      collection: collection,
                      delivery: delivery,
                      total: collection + delivery,
                    );
                  } on FormatException {
                    // Invalid cached money must not be shown as a zero total.
                    amounts = null;
                  }
                  return SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Container(
                          padding: const EdgeInsets.all(24),
                          decoration: BoxDecoration(
                            color: AppColors.primaryLightTint,
                            borderRadius: BorderRadius.circular(16),
                          ),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.stretch,
                            children: [
                              const Icon(
                                Icons.receipt_long_outlined,
                                size: 40,
                                color: AppColors.primaryDark,
                              ),
                              const SizedBox(height: 12),
                              Text(
                                order.formattedOrderId,
                                textAlign: TextAlign.center,
                              ),
                              const SizedBox(height: 16),
                              const Text(
                                'إجمالي التحصيل',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontWeight: FontWeight.bold),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                amounts == null
                                    ? 'تعذر حساب الإجمالي من البيانات المحفوظة'
                                    : '${centsMoney(amounts.total)} ج.م',
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontSize: 24,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.primaryDark,
                                ),
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        Text(
                          order.shipmentProgress,
                          style: const TextStyle(fontWeight: FontWeight.bold),
                        ),
                        if (amounts != null)
                          for (final row in [
                            ('تحصيل الشحنات المسلّمة', amounts.collection),
                            ('سعر التوصيل', amounts.delivery),
                          ])
                            Padding(
                              padding: const EdgeInsets.symmetric(vertical: 12),
                              child: Wrap(
                                alignment: WrapAlignment.spaceBetween,
                                spacing: 16,
                                runSpacing: 8,
                                children: [
                                  Text(row.$1),
                                  Text(
                                    '${centsMoney(row.$2)} ج.م',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        const Text(
                          'لا يشمل التحصيل مبالغ الشحنات الملغاة أو غير المستلمة. سعر التوصيل هو السعر النهائي للطلب.',
                          style: TextStyle(color: AppColors.textSecondary),
                        ),
                        const SizedBox(height: 24),
                        ElevatedButton(
                          onPressed: () => context.go('/driver/home'),
                          child: const Text('تم'),
                        ),
                      ],
                    ),
                  );
                }
                return SingleChildScrollView(
                  padding: const EdgeInsets.all(16),
                  child: CaptainShipmentsCard(order: order),
                );
              }

              return SingleChildScrollView(
                padding: const EdgeInsets.only(top: 16),
                child: Column(
                  children: [
                    OrderInfoCard(order: order),
                    Container(
                      padding: const EdgeInsets.all(16),
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        boxShadow: [
                          BoxShadow(
                            color: AppColors.black.withValues(alpha: 0.05),
                            blurRadius: 10,
                            offset: const Offset(0, -4),
                          ),
                        ],
                      ),
                      child: SafeArea(
                        top: false,
                        child: ElevatedButton(
                          onPressed: () => _confirmDeliver(context),
                          style: ElevatedButton.styleFrom(
                            backgroundColor: AppColors.primary,
                            minimumSize: const Size(double.infinity, 50),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: const Text(
                            'توصيل الطلب',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryDeep,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}
