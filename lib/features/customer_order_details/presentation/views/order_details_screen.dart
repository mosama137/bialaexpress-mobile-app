import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/models/internal_shipment.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/order_status_colors.dart';
import '../../../../core/tour/app_tour_help_button.dart';
import '../../../../core/tour/app_tour_mixin.dart';
import '../../../../core/tour/app_tour_step.dart';
import '../../../../core/widgets/app_content.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/cached_data_banner.dart';
import '../../../../core/widgets/internal_shipment_card.dart';
import '../../../../core/widgets/network_state_view.dart';
import '../../../../core/widgets/shimmer.dart';
import '../../../customer_history/domain/entities/history_order.dart';
import '../../../customer_history/presentation/widgets/customer_order_card.dart';
import '../../../customer_products/presentation/widgets/product_thumbnail.dart';
import '../cubit/order_details_cubit.dart';
import '../cubit/order_details_state.dart';

part 'order_details_sections_part.dart';

typedef _InfoRowData = ({String label, String value, String? phone});

class OrderDetailsScreen extends StatefulWidget {
  final String orderId;

  const OrderDetailsScreen({super.key, required this.orderId});

  @override
  State<OrderDetailsScreen> createState() => _OrderDetailsScreenState();
}

class _OrderDetailsScreenState extends State<OrderDetailsScreen>
    with AppTourMixin, MinimumLoadingDelay {
  // Instance fields (never module-level) so concurrent transitions never hit
  // Duplicate GlobalKey. The receiver's phone row is unconditionally present
  // in both shipping (legacy) and shopping order details.
  final _statusChipKey = GlobalKey();
  final _receiverCallButtonKey = GlobalKey();

  bool _tourStarted = false;

  Future<void> _confirmCancelOrder(
    BuildContext context,
    HistoryOrder order,
  ) async {
    HapticFeedback.mediumImpact();
    final confirmed = await AppDialog.confirm(
      context,
      title: 'إلغاء الطلب',
      message: 'هل أنت متأكد من إلغاء الطلب ${order.displayLabel}؟',
      secondaryLabel: 'تراجع',
      primaryLabel: 'نعم، إلغاء',
      isDestructive: true,
    );
    if (confirmed != true || !context.mounted) return;
    final error = await context
        .read<OrderDetailsCubit>()
        .cancelOrder(order.orderId);
    if (!context.mounted) return;
    if (error != null) {
      AppSnackbar.error(context, error);
    } else {
      AppSnackbar.success(context, 'تم إلغاء الطلب بنجاح');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: BlocBuilder<OrderDetailsCubit, OrderDetailsState>(
        builder: (context, state) {
          setTourAvailable(state is OrderDetailsSuccess && minimumDelayElapsed);

          final loadedOrder =
              state is OrderDetailsSuccess && minimumDelayElapsed
              ? state.order
              : null;

          return Scaffold(
            backgroundColor: AppColors.surface,
            appBar: AppBar(
              backgroundColor: AppColors.white,
              foregroundColor: AppColors.textPrimary,
              surfaceTintColor: AppColors.white,
              elevation: 0,
              scrolledUnderElevation: 0,
              centerTitle: false,
              toolbarHeight:
                  56.0 +
                  (MediaQuery.textScalerOf(context).scale(17) - 17)
                          .clamp(0, double.infinity)
                          .toDouble() *
                      3,
              bottom: const PreferredSize(
                preferredSize: Size.fromHeight(1),
                child: Divider(height: 1, color: AppColors.border),
              ),
              leading: IconButton(
                icon: const Icon(
                  Icons.arrow_back_rounded,
                  color: AppColors.textPrimary,
                ),
                onPressed: () {
                  if (GoRouter.maybeOf(context) != null) {
                    context.pop();
                  } else {
                    Navigator.of(context).maybePop();
                  }
                },
              ),
              title: Text(
                loadedOrder != null
                    ? 'طلب ${loadedOrder.displayLabel}'
                    : 'تفاصيل الطلب',
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 17,
                  height: 1.3,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              actions: [AppTourHelpButton(controller: tourController)],
            ),
            body: AppContent(
              bottom: false,
              child: _buildBody(context, state),
            ),
            bottomNavigationBar: _buildBottomBar(context, state),
          );
        },
      ),
    );
  }

  Widget _buildBody(BuildContext context, OrderDetailsState state) {
    if (state is OrderDetailsLoading || !minimumDelayElapsed) {
      return const SingleChildScrollView(child: _OrderDetailsSkeleton());
    }

    if (state is OrderDetailsError) {
      return SingleChildScrollView(
        child: NetworkStateView(
          kind: NetworkViewKind.error,
          message: state.message,
          onRetry: () => context
              .read<OrderDetailsCubit>()
              .loadOrderDetails(widget.orderId),
        ),
      );
    }

    if (state is! OrderDetailsSuccess) {
      return const SizedBox.shrink();
    }

    final order = state.order;

    if (!_tourStarted) {
      _tourStarted = true;
      startTourOnce(
        tourId: 'order_details_screen_tour',
        steps: () {
          final currentState = context.read<OrderDetailsCubit>().state;
          if (currentState is! OrderDetailsSuccess) return [];
          final details = currentState.order.details;
          return [
            AppTourStep(
              targetKey: _statusChipKey,
              title: 'حالة الطلب',
              description: 'من هنا تعرف حالة طلبك الحالية ومراحل تنفيذه.',
            ),
            if ((details is ShippingOrderDetails &&
                    details.shipments.isEmpty) ||
                details is ShoppingOrderDetails)
              AppTourStep(
                targetKey: _receiverCallButtonKey,
                title: 'اتصل مباشرة',
                description:
                    'اضغط على زر الاتصال للتواصل المباشر مع الكابتن أو المستلم.',
              ),
          ];
        },
      );
    }

    return AppRefreshIndicator(
      onRefresh: () =>
          context.read<OrderDetailsCubit>().loadOrderDetails(widget.orderId),
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 28),
      slivers: [
        SliverToBoxAdapter(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
            if (state.isLocalSnapshot) ...[
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'نسخة محفوظة محلياً. تعذر التحقق من الحالة الحالية.',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    TextButton(
                      onPressed: () => context
                          .read<OrderDetailsCubit>()
                          .loadOrderDetails(widget.orderId),
                      child: const Text(
                        'تحديث حالة الطلب',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
            ],
            if (state.cachedAt != null) ...[
              CachedDataBanner(
                cachedAt: state.cachedAt!,
                onRetry: () => context
                    .read<OrderDetailsCubit>()
                    .loadOrderDetails(widget.orderId),
              ),
              const SizedBox(height: 14),
            ],

            // 1) Order summary & progress card (matches StoreOrderDetailsScreen)
            _buildHeaderSummaryCard(state),
            const SizedBox(height: 14),

            // 2) Dedicated Captain card (name, phone, and Call button)
            if (order.details is ShoppingOrderDetails ||
                order.details is ShippingOrderDetails) ...[
              _buildCaptainCard(order),
              const SizedBox(height: 14),
            ],

            // 3) Type-specific details
            if (order.details is ShoppingOrderDetails)
              ..._buildShoppingDetails(
                order.details as ShoppingOrderDetails,
                order.totalPrice,
              )
            else if (order.details is ShippingOrderDetails)
              ..._buildShippingDetails(
                order.details as ShippingOrderDetails,
                order.date,
                pending:
                    order.canCancel &&
                    state.cachedAt == null &&
                    !state.isLocalSnapshot,
              )
            else
              ..._buildFlatSummary(order),

            // 4) Delivery price summary card
            const SizedBox(height: 14),
            _buildDeliveryPriceCard(order.totalPrice),
          ],
          ),
        ),
      ],
    );
  }

  Widget _buildHeaderSummaryCard(OrderDetailsSuccess state) {
    final order = state.order;
    final statusColor = orderStatusColor(order);
    final isShipping = order.type == OrderType.shipping;

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: order.isActive
              ? statusColor.withValues(alpha: 0.42)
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
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 10,
            runSpacing: 8,
            children: [
              Wrap(
                crossAxisAlignment: WrapCrossAlignment.center,
                spacing: 8,
                runSpacing: 6,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryFaintTint,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          isShipping
                              ? Icons.local_shipping_outlined
                              : Icons.storefront_outlined,
                          size: 14,
                          color: AppColors.primaryDark,
                        ),
                        const SizedBox(width: 5),
                        Flexible(
                          child: Text(
                            isShipping ? 'طلب شحن' : 'طلب تسوق',
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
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
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      const Icon(
                        Icons.access_time_rounded,
                        size: 15,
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
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: AppColors.olive,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              _buildStatusChip(state),
            ],
          ),
          if (order.isActive) ...[
            const SizedBox(height: 14),
            _CustomerOrderProgressStrip(order: order),
          ],
        ],
      ),
    );
  }

  Widget _buildStatusChip(OrderDetailsSuccess state) {
    final color = orderStatusColor(state.order);
    return Container(
      key: _statusChipKey,
      padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: color.withValues(alpha: 0.35), width: 1),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(color: color, shape: BoxShape.circle),
          ),
          const SizedBox(width: 6),
          Flexible(
            child: Text(
              state.order.status,
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11.5,
                fontWeight: FontWeight.bold,
                color: statusLabelColor(color),
              ),
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildCaptainCard(HistoryOrder order) {
    final captain = captainOfCustomerOrder(order);
    final captainName = captain?.$1.trim();
    final captainPhone = captain?.$2?.trim();
    final hasCaptain = captainName != null && captainName.isNotEmpty;
    final hasPhone = captainPhone != null && captainPhone.isNotEmpty;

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
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isTight =
              constraints.maxWidth < 260 ||
              MediaQuery.textScalerOf(context).scale(13) >= 22;
          final captainInfoRow = Row(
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
                child: hasCaptain
                    ? Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'الكابتن: $captainName',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          if (hasPhone) ...[
                            const SizedBox(height: 2),
                            Text(
                              captainPhone,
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
                    : Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'الكابتن',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 13.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                          Text(
                            order.isActive
                                ? 'بانتظار تعيين كابتن للطلب'
                                : 'لم يتم تعيين كابتن',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12.5,
                              color: AppColors.olive,
                            ),
                          ),
                        ],
                      ),
              ),
            ],
          );

          final callButton = hasPhone
              ? Tooltip(
                  message: 'اتصال',
                  child: FilledButton.tonalIcon(
                    onPressed: () => _call(captainPhone),
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryLightTint,
                      foregroundColor: AppColors.primaryDeep,
                      minimumSize: const Size(48, 48),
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
                )
              : null;

          if (callButton == null) return captainInfoRow;
          if (isTight) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                captainInfoRow,
                const SizedBox(height: 10),
                callButton,
              ],
            );
          }
          return Row(
            children: [
              Expanded(child: captainInfoRow),
              const SizedBox(width: 8),
              callButton,
            ],
          );
        },
      ),
    );
  }

  Future<void> _call(String phoneNumber) =>
      launchUrl(Uri(scheme: 'tel', path: phoneNumber));
}
