import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/order_status_colors.dart';
import '../../../../core/tour/app_tour_mixin.dart';
import '../../../../core/tour/app_tour_step.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/cached_data_banner.dart';
import '../../../../core/widgets/network_state_view.dart';
import '../../../../core/widgets/shimmer.dart';
import '../../../../core/models/internal_shipment.dart';
import '../../../../core/widgets/internal_shipment_card.dart';
import '../../domain/entities/history_order.dart';
import '../cubit/history_cubit.dart';
import '../cubit/history_state.dart';

/// Captain name/phone live on the type-specific details object — this reads
/// through either without the call site needing to know which one it has.
(String, String?)? _captainOf(HistoryOrder order) => switch (order.details) {
  ShippingOrderDetails(:final captainName?, :final captainPhone) => (
    captainName,
    captainPhone,
  ),
  ShoppingOrderDetails(:final captainName?, :final captainPhone) => (
    captainName,
    captainPhone,
  ),
  _ => null,
};

Future<void> _call(String phoneNumber) =>
    launchUrl(Uri(scheme: 'tel', path: phoneNumber));

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen>
    with AppTourMixin, MinimumLoadingDelay {
  final _scrollController = ScrollController();

  /// null = "الكل" (no filter). Purely a client-side view filter over the
  /// already-loaded page(s) — no backend param for this exists.
  String? _selectedStatus;

  final _allChipKey = GlobalKey();
  final _firstOrderCardKey = GlobalKey();
  bool _tourStarted = false;

  @override
  void initState() {
    super.initState();
    _scrollController.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollController.hasClients || !minimumDelayElapsed) return;
    final state = context.read<HistoryCubit>().state;
    if (state is! HistorySuccess ||
        !state.orders.any(
          (order) => _selectedStatus == null || order.status == _selectedStatus,
        )) {
      return;
    }
    final position = _scrollController.position;
    if (position.hasContentDimensions &&
        position.pixels > 0 &&
        position.pixels >= position.maxScrollExtent - 200) {
      context.read<HistoryCubit>().loadMore();
    }
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onScroll);
    _scrollController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Column(
        children: [
          const Padding(
            padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
            child: Align(
              alignment: Alignment.centerRight,
              child: Text(
                'سجل الطلبات',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 20,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
            ),
          ),
          _buildFilterChips(),
          Expanded(
            child: BlocConsumer<HistoryCubit, HistoryState>(
              listenWhen: (previous, current) =>
                  current is HistorySuccess && current.snackbarMessage != null,
              listener: (context, state) {
                final message = (state as HistorySuccess).snackbarMessage;
                if (message != null) AppSnackbar.error(context, message);
              },
              builder: (context, state) {
                setTourAvailable(
                  minimumDelayElapsed &&
                      state is HistorySuccess &&
                      state.orders.any(
                        (order) =>
                            _selectedStatus == null ||
                            order.status == _selectedStatus,
                      ),
                );
                final Widget sliver;
                if (state is HistoryLoading || !minimumDelayElapsed) {
                  sliver = const SliverToBoxAdapter(child: _HistorySkeleton());
                } else if (state is HistorySuccess) {
                  final orders = _selectedStatus == null
                      ? state.orders
                      : state.orders
                            .where((o) => o.status == _selectedStatus)
                            .toList();
                  if (orders.isEmpty) {
                    sliver = SliverToBoxAdapter(
                      child: Column(
                        children: [
                          const SizedBox(height: 200),
                          Center(
                            child: Text(
                              _selectedStatus == null
                                  ? 'لا توجد طلبات سابقة في السجل'
                                  : 'لا توجد طلبات بحالة $_selectedStatus',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 16,
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  } else {
                    // Deferred until there's an order card to spotlight — a
                    // first-ever visit can land on the empty state above.
                    if (!_tourStarted) {
                      _tourStarted = true;
                      startTourOnce(
                        tourId: 'history_screen_tour',
                        prepare: () async {
                          if (!mounted || !_scrollController.hasClients) return;
                          // Replay may start with the first lazy card unmounted.
                          if (_scrollController.offset != 0) {
                            await _scrollController.animateTo(
                              0,
                              duration: const Duration(milliseconds: 250),
                              curve: Curves.easeOut,
                            );
                          }
                          if (!mounted) return;
                          await WidgetsBinding.instance.endOfFrame;
                        },
                        steps: () => [
                          AppTourStep(
                            targetKey: _allChipKey,
                            title: 'فلترة الطلبات',
                            description:
                                'اضغط على أي فلتر عشان تشوف الطلبات حسب حالتها.',
                          ),
                          AppTourStep(
                            targetKey: _firstOrderCardKey,
                            title: 'تفاصيل الطلب',
                            description:
                                'اضغط على أي طلب عشان تشوف تفاصيله، أو ألغِه لو لسه ممكن.',
                          ),
                        ],
                      );
                    }

                    sliver = SliverPadding(
                      padding: const EdgeInsets.all(16.0),
                      sliver: SliverList.builder(
                        itemCount:
                            orders.length + (state.isLoadingMore ? 1 : 0),
                        itemBuilder: (context, index) {
                          if (index == orders.length) {
                            return const Padding(
                              padding: EdgeInsets.symmetric(vertical: 20),
                              child: Center(
                                child: AppLoadingIndicator(
                                  size: 24,
                                  strokeWidth: 2.5,
                                ),
                              ),
                            );
                          }
                          final order = orders[index];
                          final statusColor = orderStatusColor(order);
                          return Card(
                            key: index == 0 ? _firstOrderCardKey : null,
                            margin: const EdgeInsets.only(bottom: 14.0),
                            color: AppColors.white,
                            surfaceTintColor: AppColors.white,
                            elevation: 2,
                            shadowColor: AppColors.black.withAlpha(20),
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(16),
                              side: BorderSide(
                                color: AppColors.border.withAlpha(80),
                                width: 1,
                              ),
                            ),
                            clipBehavior: Clip.antiAlias,
                            child: IntrinsicHeight(
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  // Status accent bar — quick visual scan without reading the chip.
                                  Container(width: 5, color: statusColor),
                                  Expanded(
                                    child: InkWell(
                                      onTap: () => context.push(
                                        '/customer/order_details/${order.orderId}',
                                      ),
                                      child: Padding(
                                        padding: const EdgeInsets.all(16.0),
                                        child: Column(
                                          crossAxisAlignment:
                                              CrossAxisAlignment.start,
                                          children: [
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                Expanded(
                                                  child: Text(
                                                    order.displayLabel,
                                                    overflow:
                                                        TextOverflow.ellipsis,
                                                    style: const TextStyle(
                                                      fontFamily: 'Cairo',
                                                      fontSize: 16,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                      color:
                                                          AppColors.textPrimary,
                                                    ),
                                                  ),
                                                ),
                                                const SizedBox(width: 8),
                                                Container(
                                                  padding:
                                                      const EdgeInsets.symmetric(
                                                        horizontal: 10,
                                                        vertical: 4,
                                                      ),
                                                  decoration: BoxDecoration(
                                                    color: statusColor
                                                        .withAlpha(30),
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          8,
                                                        ),
                                                    border: Border.all(
                                                      color: statusColor
                                                          .withAlpha(80),
                                                      width: 1,
                                                    ),
                                                  ),
                                                  child: Row(
                                                    mainAxisSize:
                                                        MainAxisSize.min,
                                                    children: [
                                                      Container(
                                                        width: 8,
                                                        height: 8,
                                                        decoration:
                                                            BoxDecoration(
                                                              color:
                                                                  statusColor,
                                                              shape: BoxShape
                                                                  .circle,
                                                            ),
                                                      ),
                                                      const SizedBox(width: 6),
                                                      Text(
                                                        order.status,
                                                        style: TextStyle(
                                                          fontFamily: 'Cairo',
                                                          fontSize: 12,
                                                          fontWeight:
                                                              FontWeight.bold,
                                                          color: statusColor,
                                                        ),
                                                      ),
                                                    ],
                                                  ),
                                                ),
                                              ],
                                            ),
                                            const SizedBox(height: 12),
                                            const Divider(
                                              color: AppColors.border,
                                              height: 1,
                                            ),
                                            const SizedBox(height: 12),
                                            Row(
                                              mainAxisAlignment:
                                                  MainAxisAlignment
                                                      .spaceBetween,
                                              children: [
                                                Row(
                                                  children: [
                                                    const Icon(
                                                      Icons
                                                          .calendar_today_rounded,
                                                      size: 16,
                                                      color: AppColors
                                                          .textSecondary,
                                                    ),
                                                    const SizedBox(width: 6),
                                                    Text(
                                                      order.date,
                                                      style: const TextStyle(
                                                        fontFamily: 'Cairo',
                                                        fontSize: 13,
                                                        color: AppColors
                                                            .textSecondary,
                                                      ),
                                                    ),
                                                  ],
                                                ),
                                                Text(
                                                  '${order.totalPrice.toStringAsFixed(order.details is ShippingOrderDetails && (order.details as ShippingOrderDetails).shipments.isNotEmpty ? 2 : 0)} ج.م',
                                                  style: const TextStyle(
                                                    fontFamily: 'Cairo',
                                                    fontSize: 16,
                                                    fontWeight: FontWeight.bold,
                                                    color:
                                                        AppColors.primaryDark,
                                                  ),
                                                ),
                                              ],
                                            ),
                                            if (order.details
                                                case ShippingOrderDetails(
                                                  :final shipments,
                                                  :final vehicleType,
                                                  :final senderName,
                                                  :final senderAddress,
                                                )
                                                when shipments.isNotEmpty) ...[
                                              const SizedBox(height: 12),
                                              Text(
                                                'الراسل: ${senderName ?? ''}\n${senderAddress ?? ''}',
                                                style: const TextStyle(
                                                  fontFamily: 'Cairo',
                                                ),
                                              ),
                                              Text(
                                                'المركبة: ${shippingVehicleLabel(vehicleType ?? '')}',
                                                style: const TextStyle(
                                                  fontFamily: 'Cairo',
                                                ),
                                              ),
                                              Text(
                                                'إجمالي التحصيل: ${centsMoney(shipments.fold<int>(0, (sum, child) => sum + child.collectionCents))} ج.م',
                                                style: const TextStyle(
                                                  fontFamily: 'Cairo',
                                                ),
                                              ),
                                              Text(
                                                'تم توصيل ${shipments.where((s) => s.isCompleted).length} من ${shipments.length}',
                                                style: const TextStyle(
                                                  fontFamily: 'Cairo',
                                                ),
                                              ),
                                              for (final child in shipments)
                                                Padding(
                                                  padding:
                                                      const EdgeInsets.only(
                                                        top: 8,
                                                      ),
                                                  child: InternalShipmentCard(
                                                    shipment: child,
                                                    compact: true,
                                                  ),
                                                ),
                                            ],
                                            if (_captainOf(order) case (
                                              final captainName,
                                              final captainPhone,
                                            )) ...[
                                              const SizedBox(height: 12),
                                              Row(
                                                children: [
                                                  Expanded(
                                                    child: Text(
                                                      captainName,
                                                      overflow:
                                                          TextOverflow.ellipsis,
                                                      style: const TextStyle(
                                                        fontFamily: 'Cairo',
                                                        fontSize: 13,
                                                        fontWeight:
                                                            FontWeight.bold,
                                                        color: AppColors
                                                            .textPrimary,
                                                      ),
                                                    ),
                                                  ),
                                                  if (captainPhone != null)
                                                    InkWell(
                                                      onTap: () =>
                                                          _call(captainPhone),
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            16,
                                                          ),
                                                      child: Container(
                                                        width: 32,
                                                        height: 32,
                                                        decoration:
                                                            const BoxDecoration(
                                                              color: AppColors
                                                                  .primaryLightTint,
                                                              shape: BoxShape
                                                                  .circle,
                                                            ),
                                                        child: const Icon(
                                                          Icons.call_rounded,
                                                          color: AppColors
                                                              .primaryDark,
                                                          size: 16,
                                                        ),
                                                      ),
                                                    ),
                                                ],
                                              ),
                                            ],
                                            if (order.canCancel) ...[
                                              const SizedBox(height: 12),
                                              SizedBox(
                                                width: double.infinity,
                                                child: OutlinedButton(
                                                  onPressed: () async {
                                                    final confirmed =
                                                        await AppDialog.confirm(
                                                          context,
                                                          title: 'إلغاء الطلب',
                                                          message:
                                                              'هل أنت متأكد من إلغاء هذا الطلب؟',
                                                          secondaryLabel:
                                                              'تراجع',
                                                          primaryLabel:
                                                              'نعم، إلغاء',
                                                          isDestructive: true,
                                                        );
                                                    if (confirmed == true &&
                                                        context.mounted) {
                                                      context
                                                          .read<HistoryCubit>()
                                                          .cancelOrder(
                                                            order.orderId,
                                                          );
                                                    }
                                                  },
                                                  style: OutlinedButton.styleFrom(
                                                    foregroundColor:
                                                        AppColors.error,
                                                    side: const BorderSide(
                                                      color: AppColors.error,
                                                    ),
                                                    shape: RoundedRectangleBorder(
                                                      borderRadius:
                                                          BorderRadius.circular(
                                                            10,
                                                          ),
                                                    ),
                                                  ),
                                                  child: const Text(
                                                    'إلغاء الطلب',
                                                    style: TextStyle(
                                                      fontFamily: 'Cairo',
                                                      fontSize: 13,
                                                      fontWeight:
                                                          FontWeight.bold,
                                                    ),
                                                  ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    );
                  }
                } else if (state is HistoryError) {
                  sliver = SliverFillRemaining(
                    hasScrollBody: false,
                    child: NetworkStateView(
                      kind: NetworkViewKind.error,
                      message: state.message,
                      onRetry: () => context.read<HistoryCubit>().loadHistory(),
                    ),
                  );
                } else {
                  sliver = const SliverToBoxAdapter(child: SizedBox.shrink());
                }
                return Column(
                  children: [
                    if (state is HistorySuccess && state.cachedAt != null)
                      CachedDataBanner(
                        cachedAt: state.cachedAt!,
                        onRetry: () =>
                            context.read<HistoryCubit>().loadHistory(),
                      )
                    else
                      const SizedBox.shrink(),
                    Expanded(
                      child: AppRefreshIndicator(
                        controller: _scrollController,
                        onRefresh: () => context
                            .read<HistoryCubit>()
                            .loadHistory(refresh: true),
                        slivers: [sliver],
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildFilterChips() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 8.0),
      child: SizedBox(
        height: 48,
        child: ListView(
          scrollDirection: Axis.horizontal,
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          children: [
            _buildFilterChip(key: _allChipKey, label: 'الكل', status: null),
            for (final status in kOrderStatusLabels) ...[
              const SizedBox(width: 8),
              _buildFilterChip(label: status, status: status),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFilterChip({
    Key? key,
    required String label,
    required String? status,
  }) {
    final isSelected = _selectedStatus == status;
    // Unselected: soft grey text on a light grey fill, no harsh black.
    // Selected: green with the same transparency the order cards' status
    // chip uses (color.withAlpha(30) fill, withAlpha(80) border).
    const color = AppColors.primary;
    return ChoiceChip(
      key: key,
      label: Text(
        label,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 13,
          fontWeight: FontWeight.bold,
          color: isSelected ? color : AppColors.textSecondary,
        ),
      ),
      selected: isSelected,
      onSelected: (_) => setState(() => _selectedStatus = status),
      selectedColor: color.withAlpha(30),
      backgroundColor: AppColors.background,
      side: BorderSide(
        color: isSelected ? color.withAlpha(80) : AppColors.border,
      ),
      showCheckmark: false,
    );
  }
}

/// Mirrors the loaded order-list shape: a few order-card placeholders,
/// each matching a card's status pill + order-number + price/date row.
class _HistorySkeleton extends StatelessWidget {
  const _HistorySkeleton();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: Padding(
        padding: const EdgeInsets.all(16.0),
        child: Column(
          children: [
            for (var index = 0; index < 4; index++) ...[
              if (index > 0) const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: const [
                        ShimmerBox(width: 90, height: 22, borderRadius: 20),
                        ShimmerBox(width: 80, height: 16, borderRadius: 4),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: const [
                        ShimmerBox(width: 60, height: 16, borderRadius: 4),
                        ShimmerBox(width: 100, height: 16, borderRadius: 4),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
