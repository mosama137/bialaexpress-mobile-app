import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/tour/app_tour_help_button.dart';
import '../../../../core/tour/app_tour_mixin.dart';
import '../../../../core/tour/app_tour_step.dart';
import '../../../../core/widgets/gradient_scaffold.dart';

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
    return GradientScaffold(
      appBar: AppBar(
        toolbarHeight:
            kToolbarHeight * MediaQuery.textScalerOf(context).scale(20) / 20,
        backgroundColor: AppColors.transparent,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const BackButtonIcon(),
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onPressed: () => context.pop(),
        ),
        actions: [AppTourHelpButton(controller: tourController)],
        title: const Text(
          'اختر نوع الشحن',
          maxLines: 2,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 20,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: SingleChildScrollView(
          padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 16.0),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'إلى أين تريد إرسال شحنتك؟',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 18,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 24),
              _buildSelectionCard(
                context: context,
                key: _insideCardKey,
                title: 'شحن داخل مدينة بيلا',
                subtitle: 'توصيل داخل بيلا',
                icon: Icons.location_city,
                isOutside: false,
              ),
              const SizedBox(height: 16),
              _buildSelectionCard(
                context: context,
                key: _outsideCardKey,
                title: 'شحن خارج مدينة بيلا',
                subtitle: 'توصيل للأماكن المجاورة',
                icon: Icons.local_shipping,
                isOutside: true,
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildSelectionCard({
    required BuildContext context,
    Key? key,
    required String title,
    required String subtitle,
    required IconData icon,
    required bool isOutside,
  }) {
    return Container(
      key: key,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.inactive, width: 1),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withAlpha(8),
            blurRadius: 12,
            offset: const Offset(0, 4),
          ),
        ],
      ),
      child: Material(
        color: AppColors.transparent,
        child: InkWell(
          onTap: () {
            context.push('/customer/shipping_request', extra: isOutside);
          },
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Flex(
              direction: MediaQuery.textScalerOf(context).scale(16) > 24
                  ? Axis.vertical
                  : Axis.horizontal,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Light green background circle with dark green icon
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryLightTint,
                    shape: BoxShape.circle,
                  ),
                  child: Icon(icon, size: 28, color: AppColors.primaryDeep),
                ),
                const SizedBox(width: 12, height: 12),
                Flexible(
                  flex: MediaQuery.textScalerOf(context).scale(16) > 24 ? 0 : 1,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        title,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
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
                    ],
                  ),
                ),
                const Icon(
                  Icons.arrow_forward,
                  size: 16,
                  color: AppColors.textSecondary,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
