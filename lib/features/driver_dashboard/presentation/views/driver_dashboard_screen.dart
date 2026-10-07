import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/order_status_colors.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../driver_home/domain/entities/captain_order_entity.dart';
import '../../../driver_home/presentation/cubit/driver_session_cubit.dart';
import '../../../driver_home/presentation/cubit/driver_session_state.dart';
import '../../../driver_order_details/presentation/widgets/captain_shipments_card.dart';

class DriverDashboardScreen extends StatelessWidget {
  const DriverDashboardScreen({super.key});

  static Future<void> _confirmDeliver(
    BuildContext context, {
    required bool isExternalShipping,
  }) async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'تأكيد تسليم الطلب',
      message: isExternalShipping
          ? 'هل أنت متأكد من إتمام تسليم هذا الطلب للمكتب؟'
          : 'هل أنت متأكد من إتمام تسليم هذا الطلب للعميل؟',
      primaryLabel: 'تم التسليم',
      secondaryLabel: 'تراجع',
    );
    if (confirmed != true || !context.mounted) return;
    context.read<DriverSessionCubit>().completeActiveOrder();
  }

  @override
  Widget build(BuildContext context) {
    return Container(
      color: AppColors.white,
      child: SafeArea(
        top: false,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: BlocBuilder<DriverSessionCubit, DriverSessionState>(
            builder: (context, state) {
              if (state is DriverSessionInitial) {
                return const Center(child: AppLoadingIndicator());
              }

              final slivers = <Widget>[
                SliverList.list(
                  children: [
                    const Padding(
                      padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
                      child: Text(
                        'الرئيسية',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    _buildStatusCard(context, state),
                    const SizedBox(height: 24),
                    const Padding(
                      padding: EdgeInsets.symmetric(horizontal: 16.0),
                      child: Text(
                        'فرص التوصيل الجديدة',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 18,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    const SizedBox(height: 16),
                  ],
                ),
                _buildBody(context, state),
              ];

              if (state.activeOrder != null) {
                return CustomScrollView(slivers: slivers);
              }
              return AppRefreshIndicator(
                onRefresh: () =>
                    context.read<DriverSessionCubit>().refreshNow(),
                slivers: slivers,
              );
            },
          ),
        ),
      ),
    );
  }

  Widget _buildBody(BuildContext context, DriverSessionState state) {
    final activeOrder = state.activeOrder;
    if (activeOrder != null) {
      return SliverPadding(
        padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
        sliver: SliverToBoxAdapter(
          child: _buildActiveOrderCard(context, activeOrder),
        ),
      );
    }

    final offer = state.availableOffer;
    return SliverPadding(
      padding: state is DriverSessionError
          ? EdgeInsets.zero
          : const EdgeInsets.symmetric(horizontal: 16.0, vertical: 8.0),
      sliver: SliverList.list(
        children: [
          if (state.availabilitySync != AvailabilitySync.confirmed) ...[
            const SizedBox(height: 80),
            _buildMessage(
              icon: Icons.sync_rounded,
              title: switch (state.availabilitySync) {
                AvailabilitySync.checking => 'جارٍ التحقق من حالة التوفر',
                AvailabilitySync.checkingAssignment =>
                  'جارٍ التحقق من الطلب المسند',
                AvailabilitySync.updating => 'جارٍ تحديث حالة التوفر',
                AvailabilitySync.offline => 'لا يوجد اتصال بالإنترنت',
                _ => 'تعذر التحقق من حالة التوفر',
              },
              subtitle: 'لم يتم تغيير حالتك تلقائياً، اسحب للأسفل للتحقق',
            ),
          ] else if (state is DriverSessionError) ...[
            const SizedBox(height: 80),
            _buildMessage(
              icon: Icons.error_outline_rounded,
              title: state.message,
              subtitle: 'اسحب للأسفل لإعادة المحاولة',
            ),
          ] else if (offer == null && !state.isAvailable) ...[
            const SizedBox(height: 80),
            _buildMessage(
              icon: Icons.power_settings_new_rounded,
              title: 'أنت غير متاح حالياً',
              subtitle: 'فعّل حالتك لاستقبال طلبات جديدة',
            ),
          ] else if (offer == null) ...[
            const SizedBox(height: 80),
            _buildMessage(
              icon: Icons.inbox_rounded,
              title: 'لا توجد فرص توصيل حالياً',
              subtitle: 'يتم التحديث تلقائياً كل 30 ثانية',
            ),
          ] else
            _buildOfferCard(
              context,
              offer,
              isAccepting: state is DriverSessionReady && state.isAccepting,
            ),
        ],
      ),
    );
  }

  Widget _buildMessage({
    required IconData icon,
    required String title,
    required String subtitle,
  }) {
    return Center(
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          Icon(icon, size: 64, color: AppColors.primary),
          const SizedBox(height: 16),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24),
            child: Text(
              title,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 18,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildStatusCard(BuildContext context, DriverSessionState state) {
    final bool isBusy = state.activeOrder != null;
    final confirmed = state.availabilitySync == AvailabilitySync.confirmed;
    final String statusText = isBusy
        ? 'في اوردر'
        : switch (state.availabilitySync) {
            AvailabilitySync.checking => 'جارٍ التحقق',
            AvailabilitySync.checkingAssignment => 'جارٍ التحقق',
            AvailabilitySync.updating => 'جارٍ التحديث',
            AvailabilitySync.offline => 'الإنترنت مقطوع',
            AvailabilitySync.failed => 'الحالة غير مؤكدة',
            AvailabilitySync.confirmed =>
              state.availableOffer != null
                  ? 'طلب جديد'
                  : (state.isAvailable ? 'متاح' : 'غير متاح'),
          };
    final Color statusColor = isBusy
        ? AppColors
              .busy // Orange for busy
        : (confirmed && state.isAvailable
              ? AppColors.primary
              : AppColors.textSecondary);

    return Container(
      margin: const EdgeInsets.all(16.0),
      padding: const EdgeInsets.symmetric(horizontal: 16.0, vertical: 12.0),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.05),
            blurRadius: 10,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 16,
        runSpacing: 8,
        children: [
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.power_settings_new_rounded,
                color: statusLabelColor(statusColor),
                size: 24,
              ),
              const SizedBox(width: 8),
              const Flexible(
                child: Text(
                  'الحالة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Flexible(
                child: Text(
                  statusText,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                    color: statusLabelColor(statusColor),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              Switch(
                value: isBusy || (confirmed && state.isAvailable),
                onChanged:
                    isBusy ||
                        !confirmed ||
                        (state is DriverSessionReady && state.isAccepting)
                    ? null
                    : (val) {
                        context.read<DriverSessionCubit>().toggleAvailability();
                      },
                activeThumbColor: AppColors.white,
                activeTrackColor: isBusy ? statusColor : AppColors.primary,
                inactiveThumbColor: AppColors.white,
                inactiveTrackColor: AppColors.textSecondary.withValues(
                  alpha: 0.5,
                ),
                // Visually greyed out or colored orange if busy
                trackColor: WidgetStateProperty.resolveWith((states) {
                  if (states.contains(WidgetState.disabled)) {
                    return isBusy
                        ? statusColor.withValues(alpha: 0.5)
                        : AppColors.textSecondary.withValues(alpha: 0.3);
                  }
                  if (states.contains(WidgetState.selected)) {
                    return AppColors.primary;
                  }
                  return AppColors.textSecondary.withValues(alpha: 0.5);
                }),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildActiveOrderCard(BuildContext context, CaptainOrderEntity order) {
    if (order.hasShipments) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          CaptainShipmentsCard(order: order, showErrors: false),
          OutlinedButton(
            onPressed: () => context.push('/driver/order_details/${order.id}'),
            child: const Text('عرض تفاصيل الطلب'),
          ),
        ],
      );
    }
    final isShopping = order.type == CaptainOrderType.shopping;
    final isExternalShipping = order.shippingType == 'EXTERNAL';
    final badgeBgColor = isShopping
        ? AppColors.primaryLightTint
        : AppColors.border;
    final badgeText = isShopping ? 'طلبات الكشك' : 'شحنات';
    final iconData = isShopping
        ? Icons.storefront_outlined
        : Icons.local_shipping_outlined;
    final iconColor = isShopping
        ? AppColors.primaryDark
        : AppColors.neutralDark;

    return InkWell(
      onTap: () => context.push('/driver/order_details/${order.id}'),
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16.0),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: AppColors.primary.withValues(alpha: 0.5),
            width: 1.5,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withValues(alpha: 0.1),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 8,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${order.deliveryCost.toStringAsFixed(2)} ج.م',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const Text(
                      'المكسب المتوقع',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBgColor,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          badgeText,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: iconColor,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: badgeBgColor.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(iconData, color: iconColor, size: 20),
                    ),
                  ],
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                Text(
                  order.formattedOrderId,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryGlow,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Text(
                    'قيد التوصيل',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                const Icon(
                  Icons.location_on_outlined,
                  color: AppColors.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'من: ${order.routeFrom}',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                const Icon(
                  Icons.person_outline,
                  color: AppColors.primary,
                  size: 20,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'إلى: ${order.routeTo}',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 24),
            if (isShopping)
              // Shopping orders must go through the collect-checklist + the
              // delivery-confirmation page first — no direct-complete shortcut.
              OutlinedButton(
                onPressed: () =>
                    context.push('/driver/order_details/${order.id}'),
                style: OutlinedButton.styleFrom(
                  minimumSize: const Size(double.infinity, 50),
                  side: const BorderSide(color: AppColors.primary),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: const Text(
                  'عرض تفاصيل الطلب',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryDark,
                  ),
                ),
              )
            else
              ElevatedButton(
                onPressed: () => _confirmDeliver(
                  context,
                  isExternalShipping: isExternalShipping,
                ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  minimumSize: const Size(double.infinity, 50),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(8),
                  ),
                ),
                child: Text(
                  isExternalShipping
                      ? 'تم التسليم للمكتب'
                      : 'تم التسليم للعميل',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryDeep,
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildOfferCard(
    BuildContext context,
    CaptainOrderEntity order, {
    required bool isAccepting,
  }) {
    final isShopping = order.type == CaptainOrderType.shopping;
    final badgeBgColor = isShopping
        ? AppColors.primaryLightTint
        : AppColors.border;
    final badgeText = isShopping ? 'طلبات الكشك' : 'شحنات';
    final iconData = isShopping
        ? Icons.storefront_outlined
        : Icons.local_shipping_outlined;
    final iconColor = isShopping
        ? AppColors.primaryDark
        : AppColors.neutralDark;

    return InkWell(
      onTap: () {
        context.push('/driver/order_details/${order.id}');
      },
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(16.0),
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(color: AppColors.inactive, width: 1),
          boxShadow: [
            BoxShadow(
              color: AppColors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              runSpacing: 8,
              children: [
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.lock_outline,
                          size: 16,
                          color: AppColors.textSecondary,
                        ),
                        SizedBox(width: 4),
                        Flexible(
                          child: Text(
                            'يظهر بعد القبول',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const Text(
                      'المكسب المتوقع',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        color: AppColors.textSecondary,
                      ),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Flexible(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: badgeBgColor,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Text(
                          badgeText,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: iconColor,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.all(8),
                      decoration: BoxDecoration(
                        color: badgeBgColor.withValues(alpha: 0.5),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Icon(iconData, color: iconColor, size: 20),
                    ),
                  ],
                ),
              ],
            ),

            const SizedBox(height: 12),

            Text(
              order.formattedOrderId,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 13,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),

            const SizedBox(height: 12),

            // Full route/receiver/shop details are revealed only after accept.
            if (order.hasShipments) ...[
              Text(
                'عدد الشحنات: ${CaptainShipment.arabicNumber(order.shipments.length)}',
              ),
              Text('المركبة: ${order.vehicleLabel}'),
              const SizedBox(height: 12),
            ],
            Container(
              padding: const EdgeInsets.symmetric(vertical: 10, horizontal: 12),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                children: [
                  const Icon(
                    Icons.info_outline,
                    size: 16,
                    color: AppColors.textSecondary,
                  ),
                  const SizedBox(width: 6),
                  const Expanded(
                    child: Text(
                      'باقي تفاصيل الطلب تظهر بعد القبول',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 16),

            // Action Buttons
            if (!order.supportsOffer) Text(order.workflow.label),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    onPressed: isAccepting || !order.supportsOffer
                        ? null
                        : () => context
                              .read<DriverSessionCubit>()
                              .declineCurrentOffer(),
                    style: OutlinedButton.styleFrom(
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      side: const BorderSide(color: AppColors.olive, width: 1),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: const Text(
                      'رفض',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        color: AppColors.textSecondary,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: ElevatedButton(
                    onPressed: isAccepting || !order.supportsOffer
                        ? null
                        : () async {
                            final cubit = context.read<DriverSessionCubit>();
                            await cubit.acceptCurrentOffer();
                            if (context.mounted &&
                                cubit.state.activeOrder?.id == order.id) {
                              context.push('/driver/order_details/${order.id}');
                            }
                          },
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                      padding: const EdgeInsets.symmetric(vertical: 12),
                      elevation: 0,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(8),
                      ),
                    ),
                    child: isAccepting
                        ? const SizedBox(
                            height: 18,
                            width: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.primaryDeep,
                            ),
                          )
                        : const Text(
                            'قبول',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              color: AppColors.primaryDeep,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
