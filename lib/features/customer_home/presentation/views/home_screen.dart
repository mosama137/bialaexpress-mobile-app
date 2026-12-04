import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/services/order_pressure_controller.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/order_status_colors.dart';
import '../../../../core/tour/app_tour_mixin.dart';
import '../../../../core/tour/app_tour_step.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/services/user_profile_service.dart';
import '../../../../core/widgets/order_pressure_banner.dart';
import '../../../../core/widgets/service_area_picker.dart';
import '../../../customer_pricing/presentation/cubit/pricing_cubit.dart';
import '../../../customer_pricing/presentation/cubit/pricing_state.dart';
import '../../../../core/widgets/shimmer.dart';
import '../../../customer_history/domain/entities/history_order.dart';
import '../../../customer_shop/presentation/cubit/shop_cubit.dart';
import '../../../customer_shop/presentation/cubit/shop_state.dart';
import '../../../customer_shop/presentation/shop_categories.dart';
import '../../../customer_shop/presentation/views/shop_category_screen.dart';
import '../cubit/ads_cubit.dart';
import '../cubit/home_cubit.dart';
import '../cubit/home_state.dart';
import '../widgets/customer_landing_header.dart';
import '../widgets/home_offers_section.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with AppTourMixin, MinimumLoadingDelay {
  final _scrollController = ScrollController();
  final _shopCardKey = GlobalKey();
  final _offersKey = GlobalKey<HomeOffersSectionState>();
  final _firstRecentOrderKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    startTourOnce(
      tourId: 'home_screen_tour',
      // Let ads and offers settle before measuring the tour targets.
      startDelay: const Duration(seconds: 5),
      prepare: () async {
        if (!mounted || !_scrollController.hasClients) return;
        if (_scrollController.offset != 0) {
          _scrollController.jumpTo(_scrollController.position.minScrollExtent);
          await WidgetsBinding.instance.endOfFrame;
        }
      },
      steps: () => [
        if (_offersKey.currentState?.hasOffers ?? false)
          AppTourStep(
            targetKey: _offersKey,
            title: 'عروض عشانك',
            description:
                'تصفح العروض الحصرية وأضفها للسلة مباشرة، واضغط "عرض المزيد" لاستعراض كل العروض وترتيبها حسب السعر أو الخصم.',
          ),
        AppTourStep(
          targetKey: _shopCardKey,
          title: 'تسوق من متاجرك المفضلة',
          description:
              'اختار القسم لتصفح المتاجر وإضافة المنتجات، وتقدر تجمع طلبات من أكتر من متجر في نفس السلة، ولطلب شحن مشوار اختار تبويب "شحن" من تحت.',
        ),
        AppTourStep(
          targetKey: _firstRecentOrderKey,
          title: 'طلباتك الأخيرة',
          description:
              'تابع أحدث طلباتك من هنا واضغط على أي طلب لمعرفة حالته وتفاصيله بسرعة.',
        ),
      ],
    );
  }

  @override
  void dispose() {
    _scrollController.dispose();
    super.dispose();
  }

  /// Keeps the category badges live without making the grid itself depend on
  /// the customer shell's provider. Standalone widget tests have no
  /// [ShopCubit] registered, so they keep rendering the plain grid.
  Widget _buildCategoryGrid() {
    if (!getIt.isRegistered<ShopCubit>()) {
      return ShopCategoryGrid(firstCardKey: _shopCardKey);
    }
    return BlocBuilder<ShopCubit, ShopState>(
      bloc: getIt<ShopCubit>(),
      builder: (context, state) => ShopCategoryGrid(
        firstCardKey: _shopCardKey,
        cartItemCounts: shopCartItemCounts(state.cart),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: ValueListenableBuilder<bool>(
        valueListenable: tourPreparing,
        builder: (context, preparing, child) => Stack(
          children: [
            ExcludeSemantics(
              excluding: preparing,
              child: AbsorbPointer(absorbing: preparing, child: child!),
            ),
            if (preparing)
              Positioned.fill(
                child: ColoredBox(
                  color: AppColors.secondary.withValues(alpha: 0.55),
                  child: Center(
                    child: SingleChildScrollView(
                      padding: const EdgeInsets.all(24),
                      child: Semantics(
                        liveRegion: true,
                        child: Card(
                          color: AppColors.white,
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: const [
                                AppLoadingIndicator(
                                  color: AppColors.primaryDark,
                                ),
                                SizedBox(height: 16),
                                Text(
                                  'جارٍ تجهيز الإرشادات…',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
          ],
        ),
        child: AppRefreshIndicator(
          controller: _scrollController,
          onRefresh: () async {
            await Future.wait([
              context.read<HomeCubit>().loadRecentActivities(),
              context.read<AdsCubit>().reload(),
              _offersKey.currentState?.reload() ?? Future.value(),
              if (getIt.isRegistered<OrderPressureController>())
                getIt<OrderPressureController>().refresh(force: true),
            ]);
          },
          padding: const EdgeInsets.symmetric(horizontal: 16.0),
          slivers: [
            SliverToBoxAdapter(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const OrderPressureBanner(
                    margin: EdgeInsets.only(top: 8, bottom: 4),
                  ),
                  if (getIt.isRegistered<PricingCubit>() &&
                      getIt.isRegistered<StorageService>())
                    BlocBuilder<PricingCubit, PricingState>(
                      bloc: getIt<PricingCubit>(),
                      builder: (context, pricingState) {
                        final storage = getIt<StorageService>();
                        final unavailable =
                            storage.isOtherServiceArea ||
                            (pricingState is PricingLoaded &&
                                pricingState.pricing.serviceUnavailable);
                        if (!unavailable) return const SizedBox.shrink();
                        final msg = pricingState is PricingLoaded &&
                                pricingState.pricing.message != null
                            ? pricingState.pricing.message!
                            : 'نعمل على التواجد في منطقتك قريباً، شكراً';
                        return Padding(
                          padding: const EdgeInsets.only(top: 8, bottom: 8),
                          child: AreaUnavailableBanner(
                            message: msg,
                            onChangeArea: () async {
                              final picked = await showServiceAreaPickerDialog(
                                context,
                                initialAreaId: storage.getServiceAreaId(),
                                initialSuggestedName:
                                    storage.getSuggestedAreaName(),
                              );
                              if (picked != null) {
                                await getIt<UserProfileService>().update(
                                  serviceAreaId: picked.serviceAreaId,
                                  suggestedAreaName: picked.suggestedAreaName,
                                );
                                await getIt<PricingCubit>().load(force: true);
                              }
                            },
                          ),
                        );
                      },
                    ),
                  const CustomerLandingHeader(),
                  HomeOffersSection(key: _offersKey),
                  const SizedBox(height: 20),
                  const Text(
                    'الأقسام',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  _buildCategoryGrid(),
                  const SizedBox(height: 24),

                  const Text(
                    'طلباتك الأخيرة',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 8),

                  BlocBuilder<HomeCubit, HomeState>(
                    builder: (context, state) {
                      // HomeState has no explicit loading state — the
                      // fetch is in flight for as long as it's still
                      // HomeInitial — so without this check, a slow first
                      // load showed "no recent activity" while it was
                      // actually still loading, indistinguishable from a
                      // genuinely empty result.
                      if (state is HomeInitial || !minimumDelayElapsed) {
                        return const _RecentActivitySkeleton();
                      }
                      if (state is! HomeLoaded || state.activities.isEmpty) {
                        return const Center(
                          child: Padding(
                            padding: EdgeInsets.symmetric(vertical: 32.0),
                            child: Text(
                              'لا توجد طلبات أخيرة',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ),
                        );
                      }
                      return Column(
                        children: [
                          for (var i = 0; i < state.activities.length; i++) ...[
                            if (i > 0) const SizedBox(height: 12),
                            KeyedSubtree(
                              key: i == 0 ? _firstRecentOrderKey : null,
                              child: _buildActivityCard(
                                context,
                                state.activities[i],
                              ),
                            ),
                          ],
                        ],
                      );
                    },
                  ),
                  const SizedBox(height: 24),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildActivityCard(BuildContext context, HistoryOrder activity) {
    final isShipping = activity.type == OrderType.shipping;
    final hasShipments =
        activity.details is ShippingOrderDetails &&
        (activity.details as ShippingOrderDetails).shipments.isNotEmpty;
    final statusColor = orderStatusColor(activity);
    return Container(
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.primaryMuted.withAlpha(50)),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withAlpha(5),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: IntrinsicHeight(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Status accent bar — quick visual scan without reading the chip.
            Container(width: 5, color: statusColor),
            Expanded(
              child: InkWell(
                onTap: () =>
                    context.push('/customer/order_details/${activity.orderId}'),
                child: Padding(
                  padding: const EdgeInsets.all(16),
                  child: Row(
                    children: [
                      Container(
                        width: 48,
                        height: 48,
                        decoration: BoxDecoration(
                          color: statusColor.withAlpha(25),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          isShipping
                              ? Icons.local_shipping_outlined
                              : Icons.storefront_outlined,
                          color: statusColor,
                        ),
                      ),
                      const SizedBox(width: 16),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              '${isShipping ? 'طلب شحن' : 'طلب تسوق'} ${activity.displayLabel}',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Wrap(
                              spacing: 8,
                              runSpacing: 6,
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: statusColor.withAlpha(30),
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    activity.status,
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 11,
                                      color: statusLabelColor(statusColor),
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                Text(
                                  activity.date,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 8),
                            Text(
                              '${activity.totalPrice.toStringAsFixed(hasShipments ? 2 : 0)} ج.م',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 14,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Mirrors the loaded activity-list shape: a few activity-card placeholders,
/// each matching an icon + title/status row and a trailing price.
class _RecentActivitySkeleton extends StatelessWidget {
  const _RecentActivitySkeleton();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: Column(
        children: [
          for (var i = 0; i < 3; i++) ...[
            if (i > 0) const SizedBox(height: 12),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const ShimmerBox(width: 48, height: 48, borderRadius: 12),
                  const SizedBox(width: 16),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        ShimmerBox(width: 140, height: 15, borderRadius: 4),
                        SizedBox(height: 8),
                        ShimmerBox(width: 90, height: 12, borderRadius: 4),
                      ],
                    ),
                  ),
                  const SizedBox(width: 8),
                  const ShimmerBox(width: 44, height: 14, borderRadius: 4),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
