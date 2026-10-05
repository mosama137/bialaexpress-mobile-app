import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/theme/order_status_colors.dart';
import '../../../../core/tour/app_tour_mixin.dart';
import '../../../../core/tour/app_tour_step.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../../core/widgets/coverage_banner.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/shimmer.dart';
import '../../../customer_history/domain/entities/history_order.dart';
import '../../domain/entities/ad.dart';
import '../cubit/ads_cubit.dart';
import '../cubit/home_cubit.dart';
import '../cubit/home_state.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen>
    with AppTourMixin, MinimumLoadingDelay {
  final PageController _carouselController = PageController();
  int _currentCarouselIndex = 0;
  Timer? _carouselTimer;

  final _shippingCardKey = GlobalKey();
  final _shopCardKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    // Load recent activities on initialization
    context.read<HomeCubit>().loadRecentActivities();
    _startCarouselTimer();
    startTourOnce(
      tourId: 'home_screen_tour',
      // The ads carousel above these cards loads asynchronously and, once
      // it arrives, pushes everything below it further down the screen —
      // without this delay the tour measures the cards' position before
      // that shift happens and ends up spotlighting empty space where they
      // used to be.
      startDelay: const Duration(seconds: 5),
      steps: () => [
        AppTourStep(
          targetKey: _shippingCardKey,
          title: 'اشحن طلباتك',
          description: 'اضغط هنا لإرسال شحنة داخل أو خارج المدينة.',
        ),
        AppTourStep(
          targetKey: _shopCardKey,
          title: 'تسوق من أكتر من مكان',
          description: 'اضغط هنا للتسوق من أكثر من متجر في نفس الطلب.',
        ),
      ],
    );
  }

  void _startCarouselTimer() {
    _carouselTimer = Timer.periodic(const Duration(seconds: 4), (timer) {
      if (_carouselController.hasClients) {
        _carouselController.nextPage(
          duration: const Duration(milliseconds: 500),
          curve: Curves.easeInOut,
        );
      }
    });
  }

  @override
  void dispose() {
    _carouselTimer?.cancel();
    _carouselController.dispose();
    super.dispose();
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
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'الرئيسية',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ),
            Expanded(
              child: AppRefreshIndicator(
                onRefresh: () async {
                  await Future.wait([
                    context.read<HomeCubit>().loadRecentActivities(),
                    context.read<AdsCubit>().reload(),
                  ]);
                },
                padding: const EdgeInsets.symmetric(horizontal: 16.0),
                slivers: [
                  SliverToBoxAdapter(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const SizedBox(height: 8),
                        const CoverageBanner(showAvailable: false),
                        // 1. Carousel Section — hidden entirely when there are no
                        // ads, rather than showing an empty-state placeholder.
                        BlocBuilder<AdsCubit, List<Ad>>(
                          builder: (context, ads) {
                            if (ads.isEmpty) return const SizedBox.shrink();
                            return Column(
                              children: [
                                _buildCarouselSection(ads),
                                const SizedBox(height: 24),
                              ],
                            );
                          },
                        ),

                        // 2. Action Cards Section
                        _buildActionCardsSection(context),
                        const SizedBox(height: 28),

                        // 3. Recent Activity Section Header
                        const Text(
                          'نشاطك الأخير',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 18,
                            fontWeight: FontWeight.bold,
                            color: AppColors.textPrimary,
                          ),
                        ),
                        const SizedBox(height: 8),

                        // 5. Recent Activity List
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
                            if (state is! HomeLoaded ||
                                state.activities.isEmpty) {
                              return const Center(
                                child: Padding(
                                  padding: EdgeInsets.symmetric(vertical: 32.0),
                                  child: Text(
                                    'لا توجد أنشطة مؤخراً',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              );
                            }
                            return ListView.separated(
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              itemCount: state.activities.length,
                              separatorBuilder: (context, index) =>
                                  const SizedBox(height: 12),
                              itemBuilder: (context, index) {
                                return _buildActivityCard(
                                  context,
                                  state.activities[index],
                                );
                              },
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
          ],
        ),
      ),
    );
  }

  Widget _buildCarouselSection(List<Ad> ads) {
    if (_currentCarouselIndex >= ads.length) _currentCarouselIndex = 0;
    return Column(
      children: [
        AspectRatio(
          aspectRatio: 16 / 9,
          child: ClipRRect(
            borderRadius: BorderRadius.circular(24),
            child: PageView.builder(
              controller: _carouselController,
              onPageChanged: (index) {
                setState(() {
                  _currentCarouselIndex = index % ads.length;
                });
              },
              itemBuilder: (context, index) {
                final adIndex = index % ads.length;
                return CachedNetworkImage(
                  imageUrl: ads[adIndex].imgUrl,
                  fit: BoxFit.fill,
                  width: double.infinity,
                  height: double.infinity,
                  errorWidget: (context, url, error) => const SizedBox.shrink(),
                );
              },
            ),
          ),
        ),
        const SizedBox(height: 12),
        // Dots Indicator
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(ads.length, (index) {
            final isActive = index == _currentCarouselIndex;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 300),
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: isActive ? 24 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: isActive ? AppColors.primary : AppColors.inactive,
                borderRadius: BorderRadius.circular(999),
              ),
            );
          }),
        ),
      ],
    );
  }

  Widget _buildActionCardsSection(BuildContext context) {
    return Row(
      children: [
        // Right Action: شحن
        Expanded(
          child: _buildActionCard(
            key: _shippingCardKey,
            title: 'شحن',
            subtitle: 'خاص بالمتاجر الالكترونية',
            icon: Icons.local_shipping_outlined,
            onTap: () {
              context.push('/customer/shipping_type');
            },
          ),
        ),
        const SizedBox(width: 16),
        // Left Action: تسوق
        Expanded(
          child: _buildActionCard(
            key: _shopCardKey,
            title: 'تسوق',
            subtitle: 'تقدر تتسوق من اكتر من مكان',
            icon: Icons.storefront_outlined,
            onTap: () {
              context.push('/customer/shop');
            },
          ),
        ),
      ],
    );
  }

  Widget _buildActionCard({
    Key? key,
    required String title,
    String? subtitle,
    required IconData icon,
    required VoidCallback onTap,
  }) {
    return InkWell(
      key: key,
      onTap: onTap,
      borderRadius: BorderRadius.circular(20),
      child: Container(
        height: 165,
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: const Color(
              0xFFC2C9B4,
            ).withAlpha(76), // rgba(194, 201, 180, 0.3) equivalent
            width: 1,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.black.withAlpha(10),
              blurRadius: 10,
              offset: const Offset(0, 4),
            ),
          ],
        ),
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            Icon(icon, size: 40, color: AppColors.primary),
            const SizedBox(height: 16),
            Text(
              title,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 16,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            if (subtitle != null) ...[
              const SizedBox(height: 4),
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                child: Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ),
            ],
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
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 15,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 6),
                            Row(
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
                                      color: statusColor,
                                      fontWeight: FontWeight.bold,
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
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
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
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
