import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/tour/app_tour_mixin.dart';
import '../../../../core/tour/app_tour_step.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/cached_data_banner.dart';
import '../../../../core/widgets/network_state_view.dart';
import '../../../../core/widgets/shimmer.dart';
import '../../domain/entities/order_status_mapper.dart';
import '../cubit/history_cubit.dart';
import '../cubit/history_state.dart';
import '../widgets/customer_order_card.dart';

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({super.key});

  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen>
    with AppTourMixin, MinimumLoadingDelay {
  final _scrollController = ScrollController();

  String? get _selectedStatus => context.read<HistoryCubit>().selectedStatus;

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
    if (state is! HistorySuccess || state.orders.isEmpty) {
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
    return ColoredBox(
      color: AppColors.surface,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: BlocConsumer<HistoryCubit, HistoryState>(
          listenWhen: (previous, current) =>
              current is HistorySuccess && current.snackbarMessage != null,
          listener: (context, state) {
            final message = (state as HistorySuccess).snackbarMessage;
            if (message != null) AppSnackbar.error(context, message);
          },
          builder: (context, state) {
            setTourAvailable(minimumDelayElapsed && state is HistorySuccess);
            final Widget sliver;
            if (state is HistoryLoading || !minimumDelayElapsed) {
              sliver = const SliverToBoxAdapter(child: _HistorySkeleton());
            } else if (state is HistorySuccess) {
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
                          'اضغط على أي طلب عشان تشوف تفاصيله وتتواصل مع الكابتن أو تلغيه.',
                    ),
                  ],
                );
              }
              final orders = state.orders;
              if (orders.isEmpty) {
                sliver = SliverFillRemaining(
                  hasScrollBody: false,
                  child: Padding(
                    padding: const EdgeInsets.all(28),
                    child: Center(
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 78,
                            height: 78,
                            decoration: const BoxDecoration(
                              color: AppColors.primaryFaintTint,
                              shape: BoxShape.circle,
                            ),
                            child: Icon(
                              Icons.receipt_long_outlined,
                              size: 36,
                              color: AppColors.primaryDark.withValues(
                                alpha: 0.75,
                              ),
                            ),
                          ),
                          const SizedBox(height: 14),
                          Text(
                            _selectedStatus == null
                                ? 'لا توجد طلبات سابقة في السجل'
                                : 'لا توجد طلبات بحالة ${mapOrderStatus(_selectedStatus!).label}',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 15.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              } else {
                sliver = SliverPadding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
                  sliver: SliverList.separated(
                    itemCount: orders.length + (state.isLoadingMore ? 1 : 0),
                    separatorBuilder: (_, _) => const SizedBox(height: 12),
                    itemBuilder: (context, index) {
                      if (index == orders.length) {
                        return const Padding(
                          padding: EdgeInsets.symmetric(vertical: 16),
                          child: Center(
                            child: AppLoadingIndicator(
                              size: 24,
                              strokeWidth: 2.5,
                            ),
                          ),
                        );
                      }
                      final order = orders[index];
                      return CustomerOrderCard(
                        key: index == 0 ? _firstOrderCardKey : null,
                        order: order,
                        onTap: () => context.push(
                          '/customer/order_details/${order.orderId}',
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

            return AppRefreshIndicator(
              controller: _scrollController,
              onRefresh: () =>
                  context.read<HistoryCubit>().loadHistory(refresh: true),
              slivers: [
                SliverToBoxAdapter(
                  child: Container(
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
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Padding(
                          padding: EdgeInsets.fromLTRB(16, 14, 16, 10),
                          child: Text(
                            'سجل الطلبات',
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 19,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                            ),
                          ),
                        ),
                        _buildFilterChips(),
                      ],
                    ),
                  ),
                ),
                SliverToBoxAdapter(
                  child: state is HistorySuccess && state.cachedAt != null
                      ? Column(
                          children: [
                            CachedDataBanner(
                              cachedAt: state.cachedAt!,
                              onRetry: () =>
                                  context.read<HistoryCubit>().loadHistory(),
                            ),
                            const Padding(
                              padding: EdgeInsets.fromLTRB(16, 8, 16, 0),
                              child: Text(
                                'تظهر الطلبات المحفوظة فقط. اتصل بالإنترنت لعرض كل النتائج.',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  color: AppColors.textSecondary,
                                  fontSize: 12,
                                ),
                              ),
                            ),
                          ],
                        )
                      : const SizedBox.shrink(),
                ),
                sliver,
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildFilterChips() {
    return Padding(
      padding: const EdgeInsets.only(bottom: 12.0),
      child: SingleChildScrollView(
        scrollDirection: Axis.horizontal,
        padding: const EdgeInsets.symmetric(horizontal: 16.0),
        child: Row(
          children: [
            _buildFilterChip(key: _allChipKey, label: 'الكل', status: null),
            for (final status in orderStatuses.entries) ...[
              const SizedBox(width: 8),
              _buildFilterChip(label: status.value.label, status: status.key),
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
    return ChoiceChip(
      key: key,
      label: Text(
        label,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 12.5,
          fontWeight: FontWeight.bold,
          color: isSelected ? AppColors.white : AppColors.textSecondary,
        ),
      ),
      selected: isSelected,
      onSelected: (_) {
        if (isSelected) return;
        context.read<HistoryCubit>().selectStatus(status);
        setState(() {});
        if (_scrollController.hasClients) _scrollController.jumpTo(0);
      },
      selectedColor: AppColors.primaryDark,
      backgroundColor: AppColors.shopSurface,
      side: BorderSide(
        color: isSelected ? AppColors.primaryDark : AppColors.primaryLightTint,
      ),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      showCheckmark: false,
    );
  }
}

/// Mirrors the compact customer order-card shape while loading.
class _HistorySkeleton extends StatelessWidget {
  const _HistorySkeleton();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 14, 16, 24),
        child: Column(
          children: [
            for (var index = 0; index < 4; index++) ...[
              if (index > 0) const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(16),
                  border: Border.all(color: AppColors.border),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: const [
                        ShimmerBox(width: 36, height: 36, borderRadius: 10),
                        SizedBox(width: 10),
                        ShimmerBox(width: 90, height: 16, borderRadius: 4),
                        Spacer(),
                        ShimmerBox(width: 76, height: 22, borderRadius: 20),
                      ],
                    ),
                    const SizedBox(height: 12),
                    const ShimmerBox(width: 140, height: 14, borderRadius: 4),
                    const SizedBox(height: 12),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: const [
                        ShimmerBox(width: 110, height: 16, borderRadius: 6),
                        ShimmerBox(width: 60, height: 16, borderRadius: 4),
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
