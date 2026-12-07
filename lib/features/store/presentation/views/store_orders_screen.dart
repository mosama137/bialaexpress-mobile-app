import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/price_formatter.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/list_skeleton.dart';
import '../../../customer_products/presentation/widgets/product_thumbnail.dart';
import '../../data/models/store_models.dart';
import '../cubit/store_orders_cubit.dart';

enum _ActiveOrderFilter { all, needsPrep, prepared }

class StoreOrdersScreen extends StatefulWidget {
  const StoreOrdersScreen({super.key});

  @override
  State<StoreOrdersScreen> createState() => _StoreOrdersScreenState();
}

class _StoreOrdersScreenState extends State<StoreOrdersScreen>
    with SingleTickerProviderStateMixin {
  late final TabController _tabController;
  _ActiveOrderFilter _activeFilter = _ActiveOrderFilter.all;

  @override
  void initState() {
    super.initState();
    _tabController = TabController(length: 2, vsync: this);
    _tabController.addListener(() {
      if (!_tabController.indexIsChanging) {
        setState(() {});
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
    HapticFeedback.mediumImpact();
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
      HapticFeedback.lightImpact();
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
    return '$dd/$mo • $hh:$mm';
  }

  String _formatRelativeTime(DateTime? dt) {
    if (dt == null) return '';
    final diff = DateTime.now().difference(dt);
    if (diff.isNegative || diff.inMinutes < 1) return 'الآن';
    if (diff.inMinutes < 60) return 'منذ ${diff.inMinutes} د';
    if (diff.inHours < 24) return 'منذ ${diff.inHours} س';
    if (diff.inDays < 7) return 'منذ ${diff.inDays} يوم';
    return _formatDateTime(dt);
  }

  String _formatTime(DateTime dt) {
    final hh = dt.hour.toString().padLeft(2, '0');
    final mm = dt.minute.toString().padLeft(2, '0');
    return '$hh:$mm';
  }

  (String, Color, IconData) _statusMeta(StoreOrderModel order) {
    if (order.isCancelled) {
      return ('ملغي', AppColors.error, Icons.cancel_outlined);
    }
    if (order.isCompleted) {
      return ('مكتمل', AppColors.primaryDark, Icons.verified_rounded);
    }
    if (order.isPickedUp) {
      return ('مع الكابتن', AppColors.primaryDark, Icons.delivery_dining_rounded);
    }
    if (order.isPrepared) {
      return ('جاهز للاستلام', AppColors.success, Icons.check_circle_rounded);
    }
    if (order.orderStatus == 'IN_PROGRESS') {
      return ('قيد التجهيز', AppColors.busy, Icons.local_fire_department_rounded);
    }
    return ('طلب جديد', AppColors.busy, Icons.notifications_active_rounded);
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
                      preparingIds: state.preparingIds,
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
                      preparingIds: state.preparingIds,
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
    required Set<int> preparingIds,
    required String emptyTitle,
    required String emptySubtitle,
    required IconData emptyIcon,
    required Future<void> Function() onRefresh,
  }) {
    if (loading && orders.isEmpty) {
      return const ListSkeleton(
        itemCount: 4,
        itemHeight: 196,
        padding: EdgeInsets.all(16),
        spacing: 14,
        borderRadius: 18,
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
    final (statusLabel, statusColor, statusIcon) = _statusMeta(order);
    final isUrgent = order.canMarkPrepared;
    final headerBg = isUrgent
        ? AppColors.busy.withValues(alpha: 0.08)
        : order.isCancelled
        ? AppColors.error.withValues(alpha: 0.06)
        : AppColors.primaryFaintTint;

    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(
          color: isUrgent
              ? AppColors.busy.withValues(alpha: 0.45)
              : AppColors.border,
          width: isUrgent ? 1.4 : 1,
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.04),
            blurRadius: 12,
            offset: const Offset(0, 3),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header strip
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            color: headerBg,
            child: Row(
              children: [
                Container(
                  width: 36,
                  height: 36,
                  decoration: BoxDecoration(
                    color: statusColor.withValues(alpha: 0.14),
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(statusIcon, size: 19, color: statusColor),
                ),
                const SizedBox(width: 10),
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
                        Row(
                          children: [
                            Text(
                              _formatRelativeTime(order.createdAt),
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11.5,
                                fontWeight: FontWeight.w700,
                                color: isUrgent
                                    ? AppColors.busy
                                    : AppColors.primaryDark,
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '(${_formatDateTime(order.createdAt)})',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                color: AppColors.olive,
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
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

          // Progress stepper for active non-cancelled orders
          if (order.isActiveOrder && !order.isCancelled)
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
              child: _OrderProgressStrip(order: order),
            ),

          // Body
          Padding(
            padding: const EdgeInsets.all(14),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Items header
                Row(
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
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 8,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${order.totalItemsCount} ${order.totalItemsCount == 1 ? 'صنف' : 'أصناف'}',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                for (int i = 0; i < order.items.length; i++) ...[
                  if (i > 0)
                    const Divider(height: 16, color: AppColors.border),
                  _buildItemRow(order.items[i]),
                ],

                const SizedBox(height: 14),

                // Captain card
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 10,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.shopSurface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.primaryLightTint),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 36,
                        height: 36,
                        decoration: BoxDecoration(
                          color: AppColors.white,
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(
                          Icons.delivery_dining_rounded,
                          size: 20,
                          color: AppColors.primaryDark,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: order.captain != null
                            ? Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    'الكابتن: ${order.captain!.name}',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 13,
                                      fontWeight: FontWeight.bold,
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
                                        color: AppColors.olive,
                                      ),
                                    ),
                                ],
                              )
                            : const Text(
                                'بانتظار تعيين كابتن للطلب',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 12.5,
                                  fontWeight: FontWeight.w600,
                                  color: AppColors.olive,
                                ),
                              ),
                      ),
                      if (order.captain != null &&
                          order.captain!.phone.isNotEmpty)
                        FilledButton.tonalIcon(
                          onPressed: () => _callCaptain(order.captain!.phone),
                          style: FilledButton.styleFrom(
                            backgroundColor: AppColors.primaryLightTint,
                            foregroundColor: AppColors.primaryDeep,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(10),
                            ),
                          ),
                          icon: const Icon(Icons.call_rounded, size: 16),
                          label: const Text(
                            'اتصال',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12,
                              fontWeight: FontWeight.bold,
                            ),
                          ),
                        ),
                    ],
                  ),
                ),

                // Paid amount or estimated subtotal
                if (order.paidAmount != null &&
                    order.paidAmount!.trim().isNotEmpty) ...[
                  const SizedBox(height: 10),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 9,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.primaryFaintTint,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.primaryLightTint),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'إجمالي المشتريات المسجل',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 12.5,
                            fontWeight: FontWeight.w700,
                            color: AppColors.primaryDeep,
                          ),
                        ),
                        Text(
                          '${formatPriceValue(order.paidAmount)} ج.م',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14.5,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryDark,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],

                // Prepared state / Action button
                if (order.isPrepared) ...[
                  const SizedBox(height: 12),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppColors.success.withValues(alpha: 0.1),
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppColors.success.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.check_circle_rounded,
                          size: 19,
                          color: AppColors.primaryDark,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            'تم التجهيز الساعة ${_formatTime(order.preparedAt!)} • جاهز للاستلام',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.primaryDeep,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ] else if (order.canMarkPrepared) ...[
                  const SizedBox(height: 14),
                  SizedBox(
                    width: double.infinity,
                    height: 48,
                    child: ElevatedButton.icon(
                      onPressed: isPreparing
                          ? null
                          : () => _confirmPrepared(order),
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
                        isPreparing
                            ? 'جارٍ التأكيد...'
                            : 'تم التجهيز — إشعار الكابتن',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 14.5,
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
            size: 48,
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
                  fontSize: 13.5,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: AppColors.primaryFaintTint,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Text(
                  '×${item.formattedQuantity} ${item.unit}',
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
        if (hasPrice) ...[
          const SizedBox(width: 8),
          Text(
            '${formatPriceValue(item.price)} ج.م',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13.5,
              fontWeight: FontWeight.bold,
              color: AppColors.primaryDark,
            ),
          ),
        ],
      ],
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
        Expanded(
          child: _ProgressConnector(filled: step2Done),
        ),
        _ProgressNode(
          label: 'تم التجهيز',
          done: step2Done,
          active: !step2Done,
        ),
        Expanded(
          child: _ProgressConnector(filled: step3Done),
        ),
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
          width: 20,
          height: 20,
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
              ? const Icon(Icons.check_rounded, size: 12, color: AppColors.white)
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
        const SizedBox(height: 3),
        Text(
          label,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 10,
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
      margin: const EdgeInsets.only(bottom: 16, left: 4, right: 4),
      decoration: BoxDecoration(
        color: filled ? AppColors.primaryDark : AppColors.border,
        borderRadius: BorderRadius.circular(2),
      ),
    );
  }
}
