import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/price_formatter.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../core/widgets/list_skeleton.dart';
import '../../data/models/store_models.dart';
import '../cubit/store_orders_cubit.dart';
import '../widgets/store_order_helpers.dart';
import 'store_order_details_screen.dart';

enum _ActiveOrderFilter { all, needsPrep, prepared }

class StoreOrdersScreen extends StatefulWidget {
  const StoreOrdersScreen({super.key});

  @override
  State<StoreOrdersScreen> createState() => _StoreOrdersScreenState();
}

class _StoreOrdersScreenState extends State<StoreOrdersScreen>
    with SingleTickerProviderStateMixin {
  static const _tabReloadThrottle = Duration(seconds: 15);
  late final TabController _tabController;
  _ActiveOrderFilter _activeFilter = _ActiveOrderFilter.all;
  DateTime? _lastActiveTabReload;
  DateTime? _lastHistoryTabReload;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _lastActiveTabReload = now;
    _lastHistoryTabReload = now;
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() {});
        final currentNow = DateTime.now();
        if (_tabController.index == 0) {
          if (_lastActiveTabReload == null ||
              currentNow.difference(_lastActiveTabReload!) >= _tabReloadThrottle) {
            _lastActiveTabReload = currentNow;
            context.read<StoreOrdersCubit>().loadActive(silent: true);
          }
        } else {
          if (_lastHistoryTabReload == null ||
              currentNow.difference(_lastHistoryTabReload!) >= _tabReloadThrottle) {
            _lastHistoryTabReload = currentNow;
            context.read<StoreOrdersCubit>().loadHistory(silent: true);
          }
        }
      }
    });
  }

  @override
  void dispose() {
    _tabController.dispose();
    super.dispose();
  }

  void _openOrderDetails(StoreOrderModel order) {
    HapticFeedback.selectionClick();
    final cubit = context.read<StoreOrdersCubit>();
    if (GoRouter.maybeOf(context) != null) {
      context.push(
        '/store/orders/${order.shopOrderId}',
        extra: StoreOrderDetailsArgs(order: order, cubit: cubit),
      );
      return;
    }
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => BlocProvider.value(
          value: cubit,
          child: StoreOrderDetailsScreen(
            shopOrderId: order.shopOrderId,
            initialOrder: order,
          ),
        ),
      ),
    );
  }

  List<StoreOrderModel> _applyActiveFilter(List<StoreOrderModel> orders) {
    switch (_activeFilter) {
      case _ActiveOrderFilter.all:
        return orders;
      case _ActiveOrderFilter.needsPrep:
        return orders.where((o) => o.canMarkPrepared).toList();
      case _ActiveOrderFilter.prepared:
        return orders.where((o) => o.isPrepared || o.isPickedUp).toList();
    }
  }

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: AppColors.surface,
      child: BlocBuilder<StoreOrdersCubit, StoreOrdersState>(
        builder: (context, state) {
          final needsPrepCount =
              state.activeOrders.where((o) => o.canMarkPrepared).length;
          final preparedCount = state.activeOrders
              .where((o) => o.isPrepared || o.isPickedUp)
              .length;
          final filteredActive = _applyActiveFilter(state.activeOrders);

          return Column(
            children: [
              // Top header + segmented switcher
              Container(
                decoration: BoxDecoration(
                  color: AppColors.white,
                  border: const Border(
                    bottom: BorderSide(color: AppColors.border),
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.black.withValues(alpha: 0.025),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      children: [
                        const Expanded(
                          child: Text(
                            'طلبات المتجر',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        if (needsPrepCount > 0)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 4,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.busy.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(20),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 7,
                                  height: 7,
                                  decoration: const BoxDecoration(
                                    color: AppColors.busy,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '$needsPrepCount بانتظار التجهيز',
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.busy,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        const SizedBox(width: 4),
                        IconButton(
                          tooltip: 'تحديث الطلبات',
                          visualDensity: VisualDensity.compact,
                          onPressed: () {
                            HapticFeedback.selectionClick();
                            if (_tabController.index == 0) {
                              context.read<StoreOrdersCubit>().loadActive();
                            } else {
                              context.read<StoreOrdersCubit>().loadHistory();
                            }
                          },
                          icon: const Icon(
                            Icons.refresh_rounded,
                            color: AppColors.primaryDark,
                            size: 22,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    // Segmented Tab Switcher
                    Container(
                      height: 44,
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: TabBar(
                        controller: _tabController,
                        dividerColor: AppColors.transparent,
                        indicatorSize: TabBarIndicatorSize.tab,
                        indicator: BoxDecoration(
                          color: AppColors.white,
                          borderRadius: BorderRadius.circular(10),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.black.withValues(alpha: 0.06),
                              blurRadius: 6,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        labelColor: AppColors.primaryDark,
                        unselectedLabelColor: AppColors.olive,
                        labelStyle: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                        ),
                        unselectedLabelStyle: const TextStyle(
                          fontFamily: 'Cairo',
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                        tabs: [
                          _buildTabLabel('الحالية', state.activeOrders.length),
                          _buildTabLabel(
                            'السجل (30 يوم)',
                            state.historyOrders.length,
                          ),
                        ],
                      ),
                    ),
                    // Quick status filter chips on Active tab
                    if (_tabController.index == 0 &&
                        state.activeOrders.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      SizedBox(
                        height: 34,
                        child: ListView(
                          scrollDirection: Axis.horizontal,
                          children: [
                            _buildFilterChip(
                              label: 'الكل (${state.activeOrders.length})',
                              selected: _activeFilter == _ActiveOrderFilter.all,
                              onTap: () => setState(
                                () => _activeFilter = _ActiveOrderFilter.all,
                              ),
                            ),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              label: 'بانتظار التجهيز ($needsPrepCount)',
                              selected:
                                  _activeFilter == _ActiveOrderFilter.needsPrep,
                              accentColor: AppColors.busy,
                              onTap: () => setState(
                                () => _activeFilter =
                                    _ActiveOrderFilter.needsPrep,
                              ),
                            ),
                            const SizedBox(width: 8),
                            _buildFilterChip(
                              label: 'جاهز / مع الكابتن ($preparedCount)',
                              selected:
                                  _activeFilter == _ActiveOrderFilter.prepared,
                              accentColor: AppColors.primaryDark,
                              onTap: () => setState(
                                () =>
                                    _activeFilter = _ActiveOrderFilter.prepared,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),

              Expanded(
                child: TabBarView(
                  controller: _tabController,
                  children: [
                    _buildList(
                      orders: filteredActive,
                      loading: state.loadingActive,
                      error: state.error,
                      emptyTitle: state.activeOrders.isEmpty
                          ? 'لا توجد طلبات نشطة حالياً'
                          : 'لا توجد طلبات في هذا التصنيف',
                      emptySubtitle: state.activeOrders.isEmpty
                          ? 'سيصلك إشعار فوري بمجرد وصول طلب جديد لمتجرك.'
                          : 'جرّب عرض "الكل" لمتابعة باقي الطلبات النشطة.',
                      emptyIcon: Icons.receipt_long_outlined,
                      onRefresh: () =>
                          context.read<StoreOrdersCubit>().loadActive(),
                    ),
                    _buildList(
                      orders: state.historyOrders,
                      loading: state.loadingHistory,
                      error: state.error,
                      emptyTitle: 'لا توجد طلبات سابقة خلال آخر 30 يوماً',
                      emptySubtitle:
                          'ستظهر هنا جميع الطلبات المكتملة والملغاة لمتجرك.',
                      emptyIcon: Icons.history_rounded,
                      onRefresh: () =>
                          context.read<StoreOrdersCubit>().loadHistory(),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }

  Widget _buildTabLabel(String title, int count) {
    return Tab(
      child: Row(
        mainAxisAlignment: MainAxisAlignment.center,
        mainAxisSize: MainAxisSize.min,
        children: [
          Flexible(
            child: Text(title, maxLines: 1, overflow: TextOverflow.ellipsis),
          ),
          if (count > 0) ...[
            const SizedBox(width: 6),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
              decoration: BoxDecoration(
                color: AppColors.primaryFaintTint,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                '$count',
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildFilterChip({
    required String label,
    required bool selected,
    required VoidCallback onTap,
    Color accentColor = AppColors.primaryDark,
  }) {
    return Material(
      color: selected ? accentColor : AppColors.shopSurface,
      borderRadius: BorderRadius.circular(20),
      child: InkWell(
        onTap: () {
          HapticFeedback.selectionClick();
          onTap();
        },
        borderRadius: BorderRadius.circular(20),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(20),
            border: Border.all(
              color: selected ? accentColor : AppColors.primaryLightTint,
            ),
          ),
          child: Text(
            label,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: selected ? AppColors.white : AppColors.textSecondary,
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildList({
    required List<StoreOrderModel> orders,
    required bool loading,
    required String? error,
    required String emptyTitle,
    required String emptySubtitle,
    required IconData emptyIcon,
    required Future<void> Function() onRefresh,
  }) {
    if (loading && orders.isEmpty) {
      return const ListSkeleton(
        itemCount: 5,
        itemHeight: 112,
        padding: EdgeInsets.all(16),
        spacing: 12,
        borderRadius: 16,
      );
    }

    if (error != null && orders.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 68,
                height: 68,
                decoration: BoxDecoration(
                  color: AppColors.error.withValues(alpha: 0.1),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.cloud_off_rounded,
                  size: 34,
                  color: AppColors.error,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                error,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  color: AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 16),
              ElevatedButton.icon(
                onPressed: onRefresh,
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primaryDark,
                  foregroundColor: AppColors.white,
                  elevation: 0,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 20,
                    vertical: 11,
                  ),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                icon: const Icon(Icons.refresh_rounded, size: 18),
                label: const Text(
                  'إعادة المحاولة',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.bold,
                  ),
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
                const SizedBox(height: 52),
                Container(
                  width: 84,
                  height: 84,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryFaintTint,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(
                    emptyIcon,
                    size: 40,
                    color: AppColors.primaryDark.withValues(alpha: 0.75),
                  ),
                ),
                const SizedBox(height: 16),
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
                    color: AppColors.olive,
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
      padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
      slivers: [
        SliverList.separated(
          itemCount: orders.length,
          separatorBuilder: (_, _) => const SizedBox(height: 12),
          itemBuilder: (context, index) => _buildCompactOrderCard(orders[index]),
        ),
      ],
    );
  }

  /// Compact, fully tappable order card (no inner action buttons).
  /// Tapping anywhere opens [StoreOrderDetailsScreen].
  Widget _buildCompactOrderCard(StoreOrderModel order) {
    final (statusLabel, statusColor, statusIcon) = storeOrderStatusMeta(order);
    final isUrgent = order.canMarkPrepared;

    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: () => _openOrderDetails(order),
        borderRadius: BorderRadius.circular(16),
        splashColor: AppColors.primaryGlow,
        child: Container(
          padding: const EdgeInsets.all(14),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: isUrgent
                  ? AppColors.busy.withValues(alpha: 0.48)
                  : AppColors.border,
              width: isUrgent ? 1.4 : 1,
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
              // Row 1: Order ID + Status badge + chevron
              Row(
                children: [
                  Container(
                    width: 36,
                    height: 36,
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                    ),
                    child: Icon(statusIcon, size: 19, color: statusColor),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'طلب ${order.formattedOrderId}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 9,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: statusColor.withValues(alpha: 0.13),
                      borderRadius: BorderRadius.circular(20),
                    ),
                    child: Text(
                      statusLabel,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: statusColor,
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
                      order.captain != null
                          ? 'الكابتن: ${order.captain!.name}'
                          : 'بانتظار تعيين كابتن للطلب',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13.5,
                        fontWeight: order.captain != null
                            ? FontWeight.w700
                            : FontWeight.w600,
                        color: order.captain != null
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

              // Row 3: Compact metadata (items count + time + recorded paid amount)
              Row(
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
                      '${order.totalItemsCount} ${order.totalItemsCount == 1 ? 'صنف' : 'أصناف'}',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                  if (order.createdAt != null) ...[
                    const SizedBox(width: 8),
                    Icon(
                      Icons.schedule_rounded,
                      size: 13,
                      color: isUrgent ? AppColors.busy : AppColors.olive,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      formatStoreRelativeTime(order.createdAt),
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        fontWeight: FontWeight.w700,
                        color: isUrgent ? AppColors.busy : AppColors.olive,
                      ),
                    ),
                  ],
                  const Spacer(),
                  if (order.paidAmount != null &&
                      order.paidAmount!.trim().isNotEmpty)
                    Text(
                      '${formatPriceValue(order.paidAmount)} ج.م',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12.5,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryDark,
                      ),
                    )
                  else if (order.isPrepared)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 14,
                          color: AppColors.success,
                        ),
                        const SizedBox(width: 4),
                        Text(
                          formatStoreTime(order.preparedAt!),
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ],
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
