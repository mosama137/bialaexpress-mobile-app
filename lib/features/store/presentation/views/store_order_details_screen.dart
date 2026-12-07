import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/price_formatter.dart';
import '../../../../core/widgets/app_content.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../customer_products/presentation/widgets/product_thumbnail.dart';
import '../../data/models/store_models.dart';
import '../cubit/store_orders_cubit.dart';
import '../widgets/store_order_helpers.dart';

/// Navigation extra payload for [StoreOrderDetailsScreen].
class StoreOrderDetailsArgs {
  final StoreOrderModel order;
  final StoreOrdersCubit cubit;

  const StoreOrderDetailsArgs({required this.order, required this.cubit});
}

class StoreOrderDetailsScreen extends StatelessWidget {
  final int shopOrderId;
  final StoreOrderModel? initialOrder;

  const StoreOrderDetailsScreen({
    super.key,
    required this.shopOrderId,
    this.initialOrder,
  });

  StoreOrderModel? _resolveOrder(StoreOrdersState state) {
    for (final o in state.activeOrders) {
      if (o.shopOrderId == shopOrderId) return o;
    }
    for (final o in state.historyOrders) {
      if (o.shopOrderId == shopOrderId) return o;
    }
    return initialOrder;
  }

  Future<void> _callCaptain(BuildContext context, String phone) async {
    final clean = phone.trim();
    if (clean.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: clean);
    final launched = await launchUrl(uri);
    if (!launched && context.mounted) {
      AppSnackbar.error(context, 'تعذر إجراء الاتصال');
    }
  }

  Future<void> _confirmPrepared(
    BuildContext context,
    StoreOrderModel order,
  ) async {
    HapticFeedback.mediumImpact();
    final confirmed = await AppDialog.confirm(
      context,
      title: 'تأكيد تجهيز الطلب',
      message:
          'هل تم تجهيز جميع أصناف الطلب ${order.formattedOrderId}؟ سيتم إرسال إشعار للكابتن بأن الطلب جاهز للاستلام.',
      primaryLabel: 'تم التجهيز',
      secondaryLabel: 'إلغاء',
    );
    if (confirmed != true || !context.mounted) return;
    final error = await context
        .read<StoreOrdersCubit>()
        .markPrepared(order.shopOrderId);
    if (!context.mounted) return;
    if (error != null) {
      AppSnackbar.error(context, error);
    } else {
      HapticFeedback.lightImpact();
      AppSnackbar.success(context, 'تم تأكيد التجهيز وإشعار الكابتن بنجاح');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: BlocBuilder<StoreOrdersCubit, StoreOrdersState>(
        builder: (context, state) {
          final order = _resolveOrder(state);

          if (order == null) {
            return Scaffold(
              backgroundColor: AppColors.surface,
              appBar: AppBar(
                backgroundColor: AppColors.white,
                foregroundColor: AppColors.textPrimary,
                elevation: 0,
                title: const Text(
                  'تفاصيل الطلب',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 17,
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              body: state.loadingActive || state.loadingHistory
                  ? const Center(child: AppLoadingIndicator())
                  : const Center(
                      child: Text(
                        'تعذر العثور على تفاصيل الطلب',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 15,
                          color: AppColors.olive,
                        ),
                      ),
                    ),
            );
          }

          final (statusLabel, statusColor, statusIcon) =
              storeOrderStatusMeta(order);
          final isPreparing = state.preparingIds.contains(order.shopOrderId);

          return Scaffold(
            backgroundColor: AppColors.surface,
            appBar: AppBar(
              backgroundColor: AppColors.white,
              foregroundColor: AppColors.textPrimary,
              surfaceTintColor: AppColors.white,
              elevation: 0,
              bottom: const PreferredSize(
                preferredSize: Size.fromHeight(1),
                child: Divider(height: 1, color: AppColors.border),
              ),
              title: Text(
                'طلب ${order.formattedOrderId}',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              actions: [
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: 14),
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(statusIcon, size: 14, color: statusColor),
                          const SizedBox(width: 4),
                          Text(
                            statusLabel,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 11.5,
                              fontWeight: FontWeight.bold,
                              color: statusColor,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            body: AppContent(
              bottom: false,
              child: AppRefreshIndicator(
                onRefresh: () => context.read<StoreOrdersCubit>().loadAll(),
                padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
                slivers: [
                  SliverList.list(
                    children: [
                      // Order meta & active progress card
                      _buildHeaderSummaryCard(order),
                      const SizedBox(height: 14),

                      // Items card (clean display, no checklist)
                      _buildItemsCard(order),
                      const SizedBox(height: 14),

                      // Captain card (الكابتن: الاسم، تحته الرقم، وبجانبه زر اتصال)
                      _buildCaptainCard(context, order),

                      // Paid amount summary (if recorded)
                      if (order.paidAmount != null &&
                          order.paidAmount!.trim().isNotEmpty) ...[
                        const SizedBox(height: 14),
                        _buildPaidAmountCard(order.paidAmount!),
                      ],
                    ],
                  ),
                ],
              ),
            ),
            bottomNavigationBar: _buildBottomBar(
              context,
              order,
              isPreparing: isPreparing,
            ),
          );
        },
      ),
    );
  }

  Widget _buildHeaderSummaryCard(StoreOrderModel order) {
    final isUrgent = order.canMarkPrepared;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isUrgent
              ? AppColors.busy.withValues(alpha: 0.4)
              : AppColors.border,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.access_time_rounded,
                size: 16,
                color: AppColors.olive,
              ),
              const SizedBox(width: 6),
              if (order.createdAt != null) ...[
                Text(
                  formatStoreRelativeTime(order.createdAt),
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: isUrgent ? AppColors.busy : AppColors.primaryDark,
                  ),
                ),
                const SizedBox(width: 6),
                Text(
                  '(${formatStoreDateTime(order.createdAt)})',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    color: AppColors.olive,
                  ),
                ),
              ],
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
                decoration: BoxDecoration(
                  color: AppColors.primaryFaintTint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  '${order.totalItemsCount} ${order.totalItemsCount == 1 ? 'صنف' : 'أصناف'}',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
            ],
          ),
          if (order.isActiveOrder && !order.isCancelled) ...[
            const SizedBox(height: 14),
            _OrderProgressStrip(order: order),
          ],
        ],
      ),
    );
  }

  Widget _buildItemsCard(StoreOrderModel order) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              const Icon(
                Icons.shopping_bag_outlined,
                size: 18,
                color: AppColors.primaryDark,
              ),
              const SizedBox(width: 8),
              const Text(
                'الأصناف المطلوبة',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const Spacer(),
              if (order.estimatedItemsSubtotal != null)
                Text(
                  'التقديري: ${formatPriceValue(order.estimatedItemsSubtotal!.toStringAsFixed(2))} ج.م',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryDark,
                  ),
                ),
            ],
          ),
          const SizedBox(height: 12),
          const Divider(height: 1, color: AppColors.border),
          const SizedBox(height: 12),
          for (int i = 0; i < order.items.length; i++) ...[
            if (i > 0) const Divider(height: 18, color: AppColors.border),
            _buildItemRow(order.items[i]),
          ],
        ],
      ),
    );
  }

  Widget _buildItemRow(StoreOrderItem item) {
    final hasPrice = item.price != null && item.price!.trim().isNotEmpty;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.center,
      children: [
        Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: ProductThumbnail(
            imageUrl: item.imgUrl,
            category: '',
            size: 52,
            borderRadius: 11,
            fit: BoxFit.cover,
            enableFullScreenOnTap: true,
            fullScreenTitle: item.itemName,
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.itemName,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primaryFaintTint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '×${item.formattedQuantity} ${item.unit}',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryDark,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (hasPrice) ...[
          const SizedBox(width: 8),
          Text(
            '${formatPriceValue(item.price)} ج.م',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              fontWeight: FontWeight.bold,
              color: AppColors.primaryDark,
            ),
          ),
        ],
      ],
    );
  }

  Widget _buildCaptainCard(BuildContext context, StoreOrderModel order) {
    final captain = order.captain;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.primaryLightTint),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.03),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: AppColors.primaryFaintTint,
              borderRadius: BorderRadius.circular(13),
            ),
            child: const Icon(
              Icons.delivery_dining_rounded,
              size: 24,
              color: AppColors.primaryDark,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: captain != null
                ? Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'الكابتن: ${captain.name}',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 14,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (captain.phone.isNotEmpty) ...[
                        const SizedBox(height: 2),
                        Text(
                          captain.phone,
                          textDirection: TextDirection.ltr,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13,
                            color: AppColors.olive,
                          ),
                        ),
                      ],
                    ],
                  )
                : const Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'الكابتن',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13.5,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      Text(
                        'بانتظار تعيين كابتن للطلب',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 12.5,
                          color: AppColors.olive,
                        ),
                      ),
                    ],
                  ),
          ),
          if (captain != null && captain.phone.isNotEmpty)
            FilledButton.tonalIcon(
              onPressed: () => _callCaptain(context, captain.phone),
              style: FilledButton.styleFrom(
                backgroundColor: AppColors.primaryLightTint,
                foregroundColor: AppColors.primaryDeep,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              icon: const Icon(Icons.call_rounded, size: 17),
              label: const Text(
                'اتصال',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
        ],
      ),
    );
  }

  Widget _buildPaidAmountCard(String paidAmount) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.primaryFaintTint,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primaryLightTint),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          const Text(
            'إجمالي المشتريات المسجل',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: AppColors.primaryDeep,
            ),
          ),
          Text(
            '${formatPriceValue(paidAmount)} ج.م',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 15.5,
              fontWeight: FontWeight.bold,
              color: AppColors.primaryDark,
            ),
          ),
        ],
      ),
    );
  }

  Widget? _buildBottomBar(
    BuildContext context,
    StoreOrderModel order, {
    required bool isPreparing,
  }) {
    if (!order.canMarkPrepared && !order.isPrepared) {
      return null;
    }

    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        border: const Border(top: BorderSide(color: AppColors.border)),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.05),
            blurRadius: 12,
            offset: const Offset(0, -3),
          ),
        ],
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
          child: order.isPrepared
              ? Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.success.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(
                      color: AppColors.success.withValues(alpha: 0.35),
                    ),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(
                        Icons.check_circle_rounded,
                        size: 20,
                        color: AppColors.primaryDark,
                      ),
                      const SizedBox(width: 8),
                      Flexible(
                        child: Text(
                          'تم تجهيز الطلب الساعة ${formatStoreTime(order.preparedAt!)} • جاهز للكابتن',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 13,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryDeep,
                          ),
                        ),
                      ),
                    ],
                  ),
                )
              : SizedBox(
                  width: double.infinity,
                  height: 50,
                  child: ElevatedButton.icon(
                    onPressed: isPreparing
                        ? null
                        : () => _confirmPrepared(context, order),
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryDark,
                      foregroundColor: AppColors.white,
                      disabledBackgroundColor: AppColors.primaryMuted,
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                      elevation: 0,
                    ),
                    icon: isPreparing
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: AppLoadingIndicator(
                              size: 18,
                              strokeWidth: 2,
                              color: AppColors.white,
                            ),
                          )
                        : const Icon(Icons.task_alt_rounded, size: 20),
                    label: Text(
                      isPreparing ? 'جارٍ التأكيد...' : 'تم تجهيز الطلب',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                ),
        ),
      ),
    );
  }
}

class _OrderProgressStrip extends StatelessWidget {
  final StoreOrderModel order;

  const _OrderProgressStrip({required this.order});

  @override
  Widget build(BuildContext context) {
    final step2Done = order.isPrepared || order.isPickedUp;
    final step3Done = order.isPickedUp;

    return Row(
      children: [
        const _ProgressNode(label: 'جديد', done: true, active: false),
        Expanded(child: _ProgressConnector(filled: step2Done)),
        _ProgressNode(
          label: 'تم التجهيز',
          done: step2Done,
          active: !step2Done,
        ),
        Expanded(child: _ProgressConnector(filled: step3Done)),
        _ProgressNode(
          label: 'مع الكابتن',
          done: step3Done,
          active: step2Done && !step3Done,
        ),
      ],
    );
  }
}

class _ProgressNode extends StatelessWidget {
  final String label;
  final bool done;
  final bool active;

  const _ProgressNode({
    required this.label,
    required this.done,
    required this.active,
  });

  @override
  Widget build(BuildContext context) {
    final color = done
        ? AppColors.primaryDark
        : active
        ? AppColors.busy
        : AppColors.primaryMuted;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Container(
          width: 22,
          height: 22,
          decoration: BoxDecoration(
            color: done
                ? AppColors.primaryDark
                : active
                ? AppColors.busy.withValues(alpha: 0.14)
                : AppColors.background,
            shape: BoxShape.circle,
            border: Border.all(color: color, width: 1.6),
          ),
          child: done
              ? const Icon(Icons.check_rounded, size: 13, color: AppColors.white)
              : active
              ? Center(
                  child: Container(
                    width: 6,
                    height: 6,
                    decoration: const BoxDecoration(
                      color: AppColors.busy,
                      shape: BoxShape.circle,
                    ),
                  ),
                )
              : null,
        ),
        const SizedBox(height: 4),
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 10.5,
            fontWeight: done || active ? FontWeight.bold : FontWeight.w500,
            color: done || active ? AppColors.textPrimary : AppColors.olive,
          ),
        ),
      ],
    );
  }
}

class _ProgressConnector extends StatelessWidget {
  final bool filled;

  const _ProgressConnector({required this.filled});

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 2.5,
      margin: const EdgeInsets.only(bottom: 18, left: 4, right: 4),
      decoration: BoxDecoration(
        color: filled ? AppColors.primaryDark : AppColors.border,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
