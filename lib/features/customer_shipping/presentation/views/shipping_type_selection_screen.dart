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
      steps: () => [
        AppTourStep(
          targetKey: _roleKey,
          title: 'أنت مين؟',
          description:
              'اختار إذا كنت هتبعت شحنة، أو عايز حاجة تيجي لك من شخص تاني.',
        ),
      ],
    );
  }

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
          steps: () => [
            AppTourStep(
              targetKey: _roleKey,
              title: 'أنت مين؟',
              description:
                  'اختار إذا كنت هتبعت شحنة، أو عايز حاجة تيجي لك من شخص تاني.',
            ),
          ],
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
                      'أنت مين؟',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 10),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final stacked =
                            constraints.maxWidth < 360 ||
                            MediaQuery.textScalerOf(context).scale(13) > 20;
                        final cards = [
                          _RoleCard(
                            icon: Icons.outbox_rounded,
                            title: 'عندي شحنة هبعتها',
                            subtitle: 'شحن من عندي لعميل أو شخص',
                            onTap: () => _selectRole(ShippingPartyRole.sender),
                          ),
                          _RoleCard(
                            icon: Icons.move_to_inbox_rounded,
                            title: 'عايز حاجة تيجيلي',
                            subtitle: 'نجيب لك حاجة من شخص ونوصلها لك',
                            onTap: () =>
                                _selectRole(ShippingPartyRole.receiver),
                          ),
                        ];
                        return KeyedSubtree(
                          key: _roleKey,
                          child: stacked
                              ? Column(
                                  children: [
                                    cards[0],
                                    const SizedBox(height: 10),
                                    cards[1],
                                  ],
                                )
                              : Row(
                                  children: [
                                    Expanded(child: cards[0]),
                                    const SizedBox(width: 10),
                                    Expanded(child: cards[1]),
                                  ],
                                ),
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
      child: Material(
        color: AppColors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: const BorderSide(color: AppColors.border),
        ),
        child: InkWell(
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: AppColors.primaryFaintTint,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(icon, size: 21, color: AppColors.primaryDark),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          color: AppColors.textSecondary,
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
    );
  }
}
