import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/tour/app_tour_help_button.dart';
import '../../../../core/tour/app_tour_mixin.dart';
import '../../../../core/tour/app_tour_step.dart';
import '../../../../core/widgets/checkout_layout.dart';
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
  final _storeKey = GlobalKey();

  bool? _isOutside;
  bool _storeMode = false;

  bool get _isReceiver => widget.args.role == ShippingPartyRole.receiver;

  @override
  void initState() {
    super.initState();
    startTourOnce(
      tourId: 'shipping_scope_tour',
      steps: () => [
        AppTourStep(
          targetKey: _insideCardKey,
          title: 'شحن داخل المدينة',
          description: 'اختار ده لو التوصيل هيكون داخل بيلا.',
        ),
        AppTourStep(
          targetKey: _outsideCardKey,
          title: 'شحن خارج المدينة',
          description:
              'اختار ده لو التوصيل هيكون خارج بيلا أو للأماكن المجاورة.',
        ),
        if (!_isReceiver)
          AppTourStep(
            targetKey: _storeKey,
            title: 'عندك متجر؟',
            description: 'فعّلها لو عندك شحنات كتير وعايز تحفظ المستلمين.',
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
        storeMode: _storeMode,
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
        title: const Text(
          'مكان الشحنة',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 18,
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
              const ShippingStepProgress(
                current: 1,
                total: 4,
                title: 'المكان فين',
              ),
              const SizedBox(height: 14),
              const Text(
                'اختار نوع الشحن',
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
                      constraints.maxWidth < 340 ||
                      MediaQuery.textScalerOf(context).scale(13) > 20;
                  final cards = [
                    _ScopeCard(
                      cardKey: _insideCardKey,
                      title: 'شحن داخل مدينة بيلا',
                      subtitle: 'توصيل داخل بيلا',
                      image: 'assets/images/shipping-local.webp',
                      selected: _isOutside == false,
                      onTap: () => setState(() => _isOutside = false),
                    ),
                    _ScopeCard(
                      cardKey: _outsideCardKey,
                      title: 'شحن خارج مدينة بيلا',
                      subtitle: 'توصيل للأماكن المجاورة',
                      image: 'assets/images/shipping-outside.webp',
                      selected: _isOutside == true,
                      onTap: () => setState(() => _isOutside = true),
                    ),
                  ];
                  if (stacked) {
                    return Column(
                      children: [
                        cards[0],
                        const SizedBox(height: 12),
                        cards[1],
                      ],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(child: cards[0]),
                      const SizedBox(width: 12),
                      Expanded(child: cards[1]),
                    ],
                  );
                },
              ),
              if (!_isReceiver) ...[
                const SizedBox(height: 12),
                KeyedSubtree(
                  key: _storeKey,
                  child: _StoreModeTile(
                    value: _storeMode,
                    onChanged: (value) => setState(() => _storeMode = value),
                  ),
                ),
              ],
              const SizedBox(height: 16),
            ],
          ),
          footer: ShippingWizardFooter(
            summary: const [],
            actionLabel: 'التالي',
            onAction: _isOutside == null ? null : _continue,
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
          borderRadius: BorderRadius.circular(16),
          side: BorderSide(
            color: selected ? AppColors.primaryDark : AppColors.inactive,
            width: selected ? 1.5 : 1,
          ),
        ),
        child: InkWell(
          onTap: onTap,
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
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryDark,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      subtitle,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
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

class _StoreModeTile extends StatelessWidget {
  const _StoreModeTile({required this.value, required this.onChanged});

  final bool value;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.storefront_outlined,
            size: 18,
            color: AppColors.primaryDark,
          ),
          const SizedBox(width: 8),
          const Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'عندك متجر؟',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                Text(
                  'إضافة سريعة لعملاء متجرك وآخر المستلمين',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
          ),
          Switch(
            value: value,
            onChanged: onChanged,
            activeThumbColor: AppColors.white,
            activeTrackColor: AppColors.primaryDark,
          ),
        ],
      ),
    );
  }
}
