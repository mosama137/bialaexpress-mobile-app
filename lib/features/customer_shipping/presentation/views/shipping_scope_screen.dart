import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/models/client_service_area.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/services/user_profile_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/tour/app_tour_help_button.dart';
import '../../../../core/tour/app_tour_mixin.dart';
import '../../../../core/tour/app_tour_step.dart';
import '../../../../core/widgets/checkout_layout.dart';
import '../../../../core/widgets/service_area_picker.dart';
import '../../../customer_pricing/presentation/cubit/pricing_cubit.dart';
import '../shipping_request_args.dart';
import '../widgets/shipping_step_progress.dart';
import '../widgets/shipping_wizard_footer.dart';

class ShippingScopeScreen extends StatefulWidget {
  const ShippingScopeScreen({super.key, required this.args});

  final ShippingRequestArgs args;

  @override
  State<ShippingScopeScreen> createState() => _ShippingScopeScreenState();
}

class _ShippingScopeScreenState extends State<ShippingScopeScreen>
    with AppTourMixin {
  final _insideCardKey = GlobalKey();
  final _outsideCardKey = GlobalKey();

  bool? _isOutside;

  bool get _isReceiver => widget.args.role == ShippingPartyRole.receiver;
  String get _areaName {
    final name = getIt<StorageService>().getServiceAreaName()?.trim();
    if (name != null && name.isNotEmpty && name != 'أخرى') return name;
    return 'مدينة بيلا';
  }
  bool get _areaUnavailable => getIt<StorageService>().isOtherServiceArea;

  @override
  void initState() {
    super.initState();
    startTourOnce(
      tourId: 'shipping_scope_tour',
      steps: () => [
        AppTourStep(
          targetKey: _insideCardKey,
          title: _isReceiver ? 'استلام من داخل $_areaName' : 'شحن داخل $_areaName',
          description: _isReceiver
              ? 'اختار ده لو الشحنة هتتجاب من داخل $_areaName.'
              : 'اختار ده لو التوصيل هيكون داخل $_areaName.',
        ),
        AppTourStep(
          targetKey: _outsideCardKey,
          title: _isReceiver ? 'استلام من خارج $_areaName' : 'شحن خارج $_areaName',
          description: _isReceiver
              ? 'اختار ده لو الشحنة هتتجاب من خارج $_areaName أو الأماكن المجاورة.'
              : 'اختار ده لو التوصيل هيكون خارج $_areaName أو للأماكن المجاورة.',
        ),
      ],
    );
  }

  void _continue() {
    final isOutside = _isOutside;
    if (isOutside == null) return;
    context.push(
      '/customer/shipping_request',
      extra: ShippingRequestArgs(
        isOutside: isOutside,
        role: widget.args.role,
        scopeHandled: true,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.shopSurface,
      appBar: AppBar(
        backgroundColor: AppColors.shopSurface,
        elevation: 0,
        scrolledUnderElevation: 0,
        centerTitle: true,
        leading: IconButton(
          icon: const BackButtonIcon(),
          tooltip: MaterialLocalizations.of(context).backButtonTooltip,
          onPressed: () => context.pop(),
        ),
        actions: [AppTourHelpButton(controller: tourController)],
        title: Text(
          _isReceiver ? 'مكان الاستلام' : 'مكان الشحنة',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 17,
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
      ),
      body: Directionality(
        textDirection: TextDirection.rtl,
        child: CheckoutLayout(
          content: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              ShippingStepProgress(
                current: 1,
                total: 4,
                title: _isReceiver ? 'مكان الاستلام' : 'المكان فين',
              ),
              const SizedBox(height: 14),
              Text(
                _isReceiver ? 'اختار مكان الاستلام' : 'اختار نوع الشحن',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.bold,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 10),
              LayoutBuilder(
                builder: (context, constraints) {
                  final stacked =
                      constraints.maxWidth < 340 ||
                      MediaQuery.textScalerOf(context).scale(13) > 20;
                  final cards = [
                    _ScopeCard(
                      cardKey: _insideCardKey,
                      title: _isReceiver
                          ? 'استلام من داخل $_areaName'
                          : 'شحن داخل $_areaName',
                      subtitle: _isReceiver
                          ? 'هنستلم الشحنة من داخل $_areaName'
                          : 'توصيل داخل $_areaName',
                      image: 'assets/images/shipping-local.webp',
                      selected: _isOutside == false,
                      onTap: () => setState(() => _isOutside = false),
                    ),
                    _ScopeCard(
                      cardKey: _outsideCardKey,
                      title: _isReceiver
                          ? 'استلام من خارج $_areaName'
                          : 'شحن خارج $_areaName',
                      subtitle: _isReceiver
                          ? 'هنستلم من خارج $_areaName أو الأماكن المجاورة'
                          : 'توصيل للأماكن المجاورة',
                      image: 'assets/images/shipping-outside.webp',
                      selected: _isOutside == true,
                      onTap: () => setState(() => _isOutside = true),
                    ),
                  ];
                  if (stacked) {
                    return Column(
                      children: [
                        cards[0],
                        const SizedBox(height: 10),
                        cards[1],
                      ],
                    );
                  }
                  return IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(child: cards[0]),
                        const SizedBox(width: 10),
                        Expanded(child: cards[1]),
                      ],
                    ),
                  );
                },
              ),
              const SizedBox(height: 16),
              if (_areaUnavailable)
                AreaUnavailableBanner(
                  message: kAreaUnavailableMessage,
                  onChangeArea: () async {
                    final storage = getIt<StorageService>();
                    final picked = await showServiceAreaPickerDialog(
                      context,
                      initialAreaId: storage.getServiceAreaId(),
                      initialSuggestedName: storage.getSuggestedAreaName(),
                    );
                    if (picked != null) {
                      await getIt<UserProfileService>().update(
                        serviceAreaId: picked.serviceAreaId,
                        suggestedAreaName: picked.suggestedAreaName,
                      );
                      await getIt<PricingCubit>().load(force: true);
                      if (mounted) setState(() {});
                    }
                  },
                ),
            ],
          ),
          footer: ShippingWizardFooter(
            summary: const [],
            actionLabel: 'التالي',
            onAction: (_isOutside == null || _areaUnavailable) ? null : _continue,
          ),
        ),
      ),
    );
  }
}

class _ScopeCard extends StatelessWidget {
  const _ScopeCard({
    required this.cardKey,
    required this.title,
    required this.subtitle,
    required this.image,
    required this.selected,
    required this.onTap,
  });

  final GlobalKey cardKey;
  final String title;
  final String subtitle;
  final String image;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: cardKey,
      button: true,
      selected: selected,
      child: Material(
        color: AppColors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? AppColors.primaryDark : AppColors.inactive,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
          borderRadius: BorderRadius.circular(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              AspectRatio(
                aspectRatio: 3 / 2,
                child: Ink.image(image: AssetImage(image), fit: BoxFit.cover),
              ),
              Padding(
                padding: const EdgeInsets.all(10),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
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
    );
  }
}
