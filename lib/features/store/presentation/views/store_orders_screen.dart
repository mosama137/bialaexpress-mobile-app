import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../data/models/store_models.dart';
import '../cubit/store_orders_cubit.dart';

class StoreOrdersScreen extends StatefulWidget {
  const StoreOrdersScreen({super.key});

  @override
  State<StoreOrdersScreen> createState() => _StoreOrdersScreenState();
}

class _StoreOrdersScreenState extends State<StoreOrdersScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        if (_tabController.index == 0) {
          context.read<StoreOrdersCubit>().loadActive(silent: true);
        } else {
          context.read<StoreOrdersCubit>().loadHistory(silent: true);
        }
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  Future<void> _confirmPrepared(StoreOrderModel order) async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'تأكيد تجهيز الطلب',
      message:
          'هل تم تجهيز جميع أصناف الطلب ${order.formattedOrderId}؟ سيتم إرسال إشعار للكابتن بأن الطلب جاهز للاستلام.',
      primaryLabel: 'تم التجهيز',
      secondaryLabel: 'إلغاء',
    );
    if (confirmed != true || !mounted) return;
    final error = await context
        .read<StoreOrdersCubit>()
        .markPrepared(order.shopOrderId);
    if (!mounted) return;
    if (error != null) {
      AppSnackbar.error(context, error);
    } else {
      AppSnackbar.success(context, 'تم تأكيد التجهيز وإشعار الكابتن بنجاح');
    }
  }

  Future<void> _callCaptain(String phone) async {
    final clean = phone.trim();
    if (clean.isEmpty) return;
    final uri = Uri(scheme: 'tel', path: clean);
    final launched = await launchUrl(uri);
    if (!launched && mounted) {
      AppSnackbar.error(context, 'تعذر إجراء الاتصال');
    }
  }

  String _formatDateTime(DateTime? dt) {
    if (dt == null) return '';
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    final dd = dt.day.toString().padLeft(2, '0');
    final mo = dt.month.toString().padLeft(2, '0');
    return '$dd/$mo - $hh:$mm';
  }

  String _formatTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  (String, Color) _statusMeta(StoreOrderModel order) {
    if (order.orderStatus == 'CANCELLED' || order.shopStatus == 'CANCELLED') {
      return ('ملغي', AppColors.error);
    }
    if (order.orderStatus == 'COMPLETED') {
      return ('مكتمل', Colors.green.shade700);
    }
    if (order.isPickedUp) {
      return ('تم الاستلام من الكابتن', Colors.teal.shade700);
    }
    if (order.isPrepared) {
      return ('جاهز للاستلام', Colors.green.shade700);
    }
    if (order.orderStatus == 'IN_PROGRESS') {
      return ('قيد التنفيذ', Colors.blue.shade700);
    }
    return ('طلب جديد', Colors.orange.shade800);
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          color: AppColors.white,
          padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'طلبات المتجر',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 8),
              TabBar(
                controller: _tabController,
                labelColor: AppColors.primaryDeep,
                unselectedLabelColor: AppColors.textSecondary,
                indicatorColor: AppColors.primary,
                indicatorWeight: 3,
                labelStyle: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.bold,
                  fontSize: 14,
                ),
                tabs: const [
                  Tab(text: 'الطلبات الحالية'),
                  Tab(text: 'السجل (آخر 30 يوم)'),
                ],
              ),
            ],
          ),
        ),
        Expanded(
          child: BlocBuilder<StoreOrdersCubit, StoreOrdersState>(
            builder: (context, state) {
              return TabBarView(
                controller: _tabController,
                children: [
                  _buildList(
                    orders: state.activeOrders,
                    loading: state.loadingActive,
                    error: state.error,
                    preparingIds: state.preparingIds,
                    emptyTitle: 'لا توجد طلبات نشطة حالياً',
                    emptySubtitle: 'سيصلك إشعار فور وصول طلب جديد لمتجرك.',
                    onRefresh: () =>
                        context.read<StoreOrdersCubit>().loadActive(),
                  ),
                  _buildList(
                    orders: state.historyOrders,
                    loading: state.loadingHistory,
                    error: state.error,
                    preparingIds: state.preparingIds,
                    emptyTitle: 'لا توجد طلبات سابقة خلال آخر 30 يوماً',
                    emptySubtitle: 'ستظهر هنا الطلبات المكتملة والملغاة.',
                    onRefresh: () =>
                        context.read<StoreOrdersCubit>().loadHistory(),
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _buildList({
    required List<StoreOrderModel> orders,
    required bool loading,
    required String? error,
    required Set<int> preparingIds,
    required String emptyTitle,
    required String emptySubtitle,
    required Future<void> Function() onRefresh,
  }) {
    if (loading && orders.isEmpty) {
      return const Center(child: AppLoadingIndicator());
    }

    if (error != null && orders.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.cloud_off_rounded, size: 48, color: AppColors.error),
              const SizedBox(height: 12),
              Text(
                error,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: onRefresh,
                icon: const Icon(Icons.refresh_rounded),
                label: const Text(
                  'إعادة المحاولة',
                  style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                ),
              ),
            ],
          ),
        ),
      );
    }

    if (orders.isEmpty) {
      return AppRefreshIndicator(
        onRefresh: onRefresh,
        padding: const EdgeInsets.all(32),
        slivers: [
          SliverToBoxAdapter(
            child: Column(
              children: [
                const SizedBox(height: 48),
                Icon(
                  Icons.receipt_long_outlined,
                  size: 56,
                  color: AppColors.textSecondary.withValues(alpha: 0.45),
                ),
                const SizedBox(height: 12),
                Text(
                  emptyTitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 16,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  emptySubtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ],
      );
    }

    return AppRefreshIndicator(
      onRefresh: onRefresh,
      padding: const EdgeInsets.all(16),
      slivers: [
        SliverList.separated(
          itemCount: orders.length,
          separatorBuilder: (_, _) => const SizedBox(height: 14),
          itemBuilder: (context, index) {
            final order = orders[index];
            return _buildOrderCard(
              order,
              isPreparing: preparingIds.contains(order.shopOrderId),
            );
          },
        ),
      ],
    );
  }

  Widget _buildOrderCard(StoreOrderModel order, {required bool isPreparing}) {
    final (statusLabel, statusColor) = _statusMeta(order);

    return Container(
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: order.canMarkPrepared
              ? AppColors.primary.withValues(alpha: 0.55)
              : AppColors.textSecondary.withValues(alpha: 0.18),
          width: order.canMarkPrepared ? 1.4 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.04),
            blurRadius: 10,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            decoration: BoxDecoration(
              color: AppColors.primaryGlow.withValues(alpha: 0.55),
              borderRadius: const BorderRadius.vertical(top: Radius.circular(15)),
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'طلب ${order.formattedOrderId}',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      if (order.createdAt != null)
                        Text(
                          _formatDateTime(order.createdAt),
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            color: AppColors.textSecondary,
                          ),
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Text(
                    statusLabel,
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11.5,
                      fontWeight: FontWeight.bold,
                      color: statusColor,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Items
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'الأصناف المطلوبة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 8),
                for (int i = 0; i < order.items.length; i++) ...[
                  if (i > 0)
                    Divider(
                      height: 14,
                      color: AppColors.textSecondary.withValues(alpha: 0.12),
                    ),
                  _buildItemRow(order.items[i]),
                ],

                const SizedBox(height: 12),
                Divider(
                  height: 1,
                  color: AppColors.textSecondary.withValues(alpha: 0.15),
                ),
                const SizedBox(height: 12),

                // Captain info (name + phone only; zero customer PII)
                Row(
                  children: [
                    const Icon(
                      Icons.delivery_dining_rounded,
                      size: 20,
                      color: AppColors.primaryDark,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: order.captain != null
                          ? Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'الكابتن: ${order.captain!.name}',
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                if (order.captain!.phone.isNotEmpty)
                                  Text(
                                    order.captain!.phone,
                                    textDirection: TextDirection.ltr,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 12,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                              ],
                            )
                          : const Text(
                              'بانتظار تعيين كابتن للطلب',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12.5,
                                color: AppColors.textSecondary,
                              ),
                            ),
                    ),
                    if (order.captain != null && order.captain!.phone.isNotEmpty)
                      IconButton.filledTonal(
                        tooltip: 'اتصال بالكابتن',
                        onPressed: () => _callCaptain(order.captain!.phone),
                        style: IconButton.styleFrom(
                          backgroundColor: AppColors.primaryGlow,
                          foregroundColor: AppColors.primaryDeep,
                        ),
                        icon: const Icon(Icons.call_rounded, size: 19),
                      ),
                  ],
                ),

                if (order.paidAmount != null && order.paidAmount!.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.teal.shade50,
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          'إجمالي المشتريات المسجل:',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: Colors.teal.shade900,
                          ),
                        ),
                        Text(
                          '${order.paidAmount} ج.م',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14,
                            fontWeight: FontWeight.bold,
                            color: Colors.teal.shade900,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                if (order.isPrepared) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.green.shade50,
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(color: Colors.green.shade200),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          Icons.check_circle_rounded,
                          size: 18,
                          color: Colors.green.shade700,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          'تم التجهيز الساعة ${_formatTime(order.preparedAt!)}',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12.5,
                            fontWeight: FontWeight.bold,
                            color: Colors.green.shade800,
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (order.canMarkPrepared) ...[
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton.icon(
                      onPressed: isPreparing ? null : () => _confirmPrepared(order),
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primary,
                        foregroundColor: AppColors.primaryDeep,
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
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
                                color: AppColors.primaryDeep,
                              ),
                            )
                          : const Icon(Icons.check_circle_outline_rounded),
                      label: Text(
                        isPreparing ? 'جارٍ التأكيد...' : 'تم التجهيز',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 15,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildItemRow(StoreOrderItem item) {
    final hasImage = item.imgUrl != null && item.imgUrl!.trim().isNotEmpty;
    return Row(
      children: [
        if (hasImage) ...[
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: CachedNetworkImage(
              imageUrl: item.imgUrl!,
              width: 44,
              height: 44,
              fit: BoxFit.cover,
              errorWidget: (_, _, _) => Container(
                width: 44,
                height: 44,
                color: AppColors.primaryGlow,
                child: const Icon(
                  Icons.shopping_bag_outlined,
                  size: 20,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
          ),
          const SizedBox(width: 10),
        ],
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.itemName,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13.5,
                  fontWeight: FontWeight.w700,
                  color: AppColors.textPrimary,
                ),
              ),
              Text(
                'الكمية: ${item.formattedQuantity} ${item.unit}',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  color: AppColors.textSecondary,
                ),
              ),
            ],
          ),
        ),
        if (item.price != null && item.price!.trim().isNotEmpty)
          Text(
            '${item.price} ج.م',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              fontWeight: FontWeight.bold,
              color: AppColors.primaryDark,
            ),
          ),
      ],
    );
  }
}
