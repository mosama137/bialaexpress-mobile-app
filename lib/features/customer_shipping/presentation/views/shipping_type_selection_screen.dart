import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/tour/app_tour_mixin.dart';
import '../../../../core/tour/app_tour_step.dart';
import '../../../../core/widgets/app_refresh_indicator.dart';
import '../../../customer_home/domain/entities/ad.dart';
import '../../../customer_home/presentation/cubit/ads_cubit.dart';
import '../../../customer_home/presentation/widgets/customer_landing_header.dart';
import '../shipping_request_args.dart';

class ShippingTypeSelectionScreen extends StatefulWidget {
  const ShippingTypeSelectionScreen({super.key});

  @override
  State<ShippingTypeSelectionScreen> createState() =>
      _ShippingTypeSelectionScreenState();
}

class _ShippingTypeSelectionScreenState
    extends State<ShippingTypeSelectionScreen>
    with AppTourMixin {
  final _roleKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    startTourOnce(
      tourId: 'shipping_type_screen_tour',
      steps: () => [_serviceTourStep()],
    );
  }

  AppTourStep _serviceTourStep() => AppTourStep(
    targetKey: _roleKey,
    title: 'اختار الخدمة',
    description: 'اختار إذا كنت هتبعت شحنة أو عايز تستلم حاجة، وهنكمل معاك.',
  );

  void _selectRole(ShippingPartyRole role) {
    context.push(
      '/customer/shipping_request/scope',
      extra: ShippingRequestArgs(role: role),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AdsCubit, List<Ad>>(
      listenWhen: (previous, current) => previous.length != current.length,
      listener: (context, ads) {
        // An inserted carousel moves the cards. Measure again after layout,
        // without delaying initial guidance or reopening a completed tour.
        stopActiveTour();
        startTourOnce(
          tourId: 'shipping_type_screen_tour',
          steps: () => [_serviceTourStep()],
        );
      },
      child: ColoredBox(
        color: AppColors.shopSurface,
        child: Directionality(
          textDirection: TextDirection.rtl,
          child: AppRefreshIndicator(
            onRefresh: () => context.read<AdsCubit>().reload(),
            padding: const EdgeInsets.symmetric(horizontal: 16),
            slivers: [
              SliverToBoxAdapter(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const CustomerLandingHeader(title: 'شحن'),
                    const Text(
                      'عايز تعمل إيه النهارده؟',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 26,
                        height: 1.3,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 7),
                    const Text(
                      'اختار الخدمة المناسبة ليك وهنكمل معاك خطوة بخطوة',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        height: 1.5,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 18),
                    KeyedSubtree(
                      key: _roleKey,
                      child: IntrinsicHeight(
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Expanded(
                              child: _RoleCard(
                                icon: Icons.outbox_outlined,
                                title: 'عندي شحنة',
                                subtitle: 'ابعت شحنة لعميل أو لشخص تاني',
                                onTap: () =>
                                    _selectRole(ShippingPartyRole.sender),
                              ),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: _RoleCard(
                                icon: Icons.move_to_inbox_outlined,
                                title: 'عايز أستلم حاجة',
                                subtitle:
                                    'هنجيبها من المكان اللي تختاره ونوصلها لك',
                                onTap: () =>
                                    _selectRole(ShippingPartyRole.receiver),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 24),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: title,
      hint: subtitle,
      excludeSemantics: true,
      child: Material(
        color: AppColors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(20),
          side: const BorderSide(color: AppColors.border),
        ),
        child: InkWell(
          onTap: onTap,
          splashColor: AppColors.primaryGlow,
          highlightColor: AppColors.primaryFaintTint,
          child: Container(
            constraints: const BoxConstraints(minHeight: 190),
            padding: const EdgeInsets.all(16),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.start,
              children: [
                Container(
                  width: 64,
                  height: 64,
                  decoration: BoxDecoration(
                    color: AppColors.primaryFaintTint,
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: Icon(icon, size: 32, color: AppColors.primaryDark),
                ),
                const SizedBox(height: 14),
                Text(
                  title,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 17,
                    height: 1.35,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  subtitle,
                  textAlign: TextAlign.center,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12.5,
                    height: 1.5,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
