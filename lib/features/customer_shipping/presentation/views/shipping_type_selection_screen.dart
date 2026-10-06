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

class ShippingTypeSelectionScreen extends StatefulWidget {
  const ShippingTypeSelectionScreen({super.key});

  @override
  State<ShippingTypeSelectionScreen> createState() =>
      _ShippingTypeSelectionScreenState();
}

class _ShippingTypeSelectionScreenState
    extends State<ShippingTypeSelectionScreen>
    with AppTourMixin {
  // Instance fields, not module-level: a module-level GlobalKey is shared by
  // every instance of this screen that ever exists, which crashes with
  // "Duplicate GlobalKey" the moment two are briefly alive at once (a route
  // transition, or this screen pushed twice) — each instance now owns its
  // own keys.
  final _insideCardKey = GlobalKey();
  final _outsideCardKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    _startTour();
  }

  void _startTour() {
    startTourOnce(
      tourId: 'shipping_type_screen_tour',
      steps: () => [
        AppTourStep(
          targetKey: _insideCardKey,
          title: 'شحن داخل المدينة',
          description: 'اختار ده لو طلبك هيتوصل لمكان داخل بيلا.',
        ),
        AppTourStep(
          targetKey: _outsideCardKey,
          title: 'شحن خارج المدينة',
          description:
              'اختار ده لو طلبك هيتوصل لمكان خارج بيلا أو للأماكن المجاورة.',
        ),
      ],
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
        _startTour();
      },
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
                    'إلى أين تريد إرسال شحنتك؟',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 18,
                      fontWeight: FontWeight.bold,
                      color: AppColors.textPrimary,
                    ),
                  ),
                  const SizedBox(height: 16),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: _buildSelectionCard(
                            context: context,
                            key: _insideCardKey,
                            title: 'شحن داخل مدينة بيلا',
                            subtitle: 'توصيل داخل بيلا',
                            image: 'assets/images/shipping-local.webp',
                            isOutside: false,
                          ),
                        ),
                        const SizedBox(width: 16),
                        Expanded(
                          child: _buildSelectionCard(
                            context: context,
                            key: _outsideCardKey,
                            title: 'شحن خارج مدينة بيلا',
                            subtitle: 'توصيل للأماكن المجاورة',
                            image: 'assets/images/shipping-outside.webp',
                            isOutside: true,
                          ),
                        ),
                      ],
                    ),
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

  Widget _buildSelectionCard({
    required BuildContext context,
    Key? key,
    required String title,
    required String subtitle,
    required String image,
    required bool isOutside,
  }) {
    return Semantics(
      key: key,
      button: true,
      child: Material(
        color: AppColors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(16),
          side: const BorderSide(color: AppColors.primaryMuted),
        ),
        child: InkWell(
          onTap: () {
            context.push('/customer/shipping_request', extra: isOutside);
          },
          borderRadius: BorderRadius.circular(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 3 / 2,
                child: Ink.image(image: AssetImage(image), fit: BoxFit.cover),
              ),
              Padding(
                padding: const EdgeInsets.all(12),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 16,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryDeep,
                      ),
                    ),
                    const SizedBox(height: 4),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    const SizedBox(height: 12),
                    const Icon(
                      Icons.arrow_forward,
                      size: 20,
                      color: AppColors.primaryDark,
                    ),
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
