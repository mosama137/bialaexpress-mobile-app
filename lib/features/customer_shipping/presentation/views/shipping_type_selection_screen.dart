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

class _ShippingTypeSelectionScreenState extends State<ShippingTypeSelectionScreen>
    with AppTourMixin {
  // Instance fields, not module-level: a module-level GlobalKey is shared by
  // every instance of this screen that ever exists, which crashes with
  // "Duplicate GlobalKey" the moment two are briefly alive at once (a route
  // transition, or this screen pushed twice) — each instance now owns its
  // own keys.
  final _roleKey = GlobalKey();
  final _insideCardKey = GlobalKey();
  final _outsideCardKey = GlobalKey();

  ShippingPartyRole? _role;
  bool _storeMode = false;

  @override
  void initState() {
    super.initState();
    setTourAvailable(false);
  }

  void _selectRole(ShippingPartyRole role) {
    if (_role == role) return;
    setState(() {
      _role = role;
      if (role != ShippingPartyRole.sender) _storeMode = false;
    });
    setTourAvailable(true);
    _startTour();
  }

  void _startTour() {
    startTourOnce(
      tourId: 'shipping_type_screen_tour',
      steps: () => [
        AppTourStep(
          targetKey: _roleKey,
          title: 'أنت مين؟',
          description:
              'اختار إذا كنت هتبعت شحنة، أو عايز حاجة تيجي لك من شخص تاني.',
        ),
        AppTourStep(
          targetKey: _insideCardKey,
          title: 'شحن داخل المدينة',
          description: 'اختار ده لو التوصيل هيكون داخل بيلا.',
        ),
        AppTourStep(
          targetKey: _outsideCardKey,
          title: 'شحن خارج المدينة',
          description: 'اختار ده لو التوصيل هيكون خارج بيلا أو للأماكن المجاورة.',
        ),
      ],
    );
  }

  void _openScope(bool isOutside) {
    final role = _role;
    if (role == null) return;
    context.push(
      '/customer/shipping_request',
      extra: ShippingRequestArgs(
        isOutside: isOutside,
        role: role,
        storeMode: _storeMode,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return BlocListener<AdsCubit, List<Ad>>(
      listenWhen: (previous, current) => previous.length != current.length,
      listener: (context, ads) {
        // An inserted carousel moves the cards. Measure again after layout,
        // without delaying initial guidance or reopening a completed tour.
        if (_role == null) return;
        stopActiveTour();
        _startTour();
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
                            selected: _role == ShippingPartyRole.sender,
                            onTap: () =>
                                _selectRole(ShippingPartyRole.sender),
                          ),
                          _RoleCard(
                            icon: Icons.move_to_inbox_rounded,
                            title: 'عايز حاجة تيجيلي',
                            subtitle: 'نجيب لك حاجة من شخص ونوصلها لك',
                            selected: _role == ShippingPartyRole.receiver,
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
                    if (_role == ShippingPartyRole.sender) ...[
                      const SizedBox(height: 10),
                      _StoreModeTile(
                        value: _storeMode,
                        onChanged: (value) =>
                            setState(() => _storeMode = value),
                      ),
                    ],
                    if (_role != null) ...[
                      const SizedBox(height: 20),
                      const Text(
                        'نوع الشحن',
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
                            _buildScopeCard(
                              key: _insideCardKey,
                              title: 'شحن داخل مدينة بيلا',
                              subtitle: 'توصيل داخل بيلا',
                              image: 'assets/images/shipping-local.webp',
                              isOutside: false,
                            ),
                            _buildScopeCard(
                              key: _outsideCardKey,
                              title: 'شحن خارج مدينة بيلا',
                              subtitle: 'توصيل للأماكن المجاورة',
                              image: 'assets/images/shipping-outside.webp',
                              isOutside: true,
                            ),
                          ];
                          return stacked
                              ? Column(
                                  children: [
                                    cards[0],
                                    const SizedBox(height: 12),
                                    cards[1],
                                  ],
                                )
                              : Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Expanded(child: cards[0]),
                                    const SizedBox(width: 12),
                                    Expanded(child: cards[1]),
                                  ],
                                );
                        },
                      ),
                    ],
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

  Widget _buildScopeCard({
    required GlobalKey key,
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
          side: const BorderSide(color: AppColors.inactive),
        ),
        child: InkWell(
          onTap: () => _openScope(isOutside),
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

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? AppColors.primaryLightTint : AppColors.white,
        clipBehavior: Clip.antiAlias,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(14),
          side: BorderSide(
            color: selected ? AppColors.primaryDark : AppColors.border,
            width: selected ? 1.5 : 1,
          ),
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
                    color: selected
                        ? AppColors.primaryDark
                        : AppColors.primaryFaintTint,
                    borderRadius: BorderRadius.circular(11),
                  ),
                  child: Icon(
                    icon,
                    size: 21,
                    color: selected ? AppColors.white : AppColors.primaryDark,
                  ),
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
                  'أنا متجر',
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
