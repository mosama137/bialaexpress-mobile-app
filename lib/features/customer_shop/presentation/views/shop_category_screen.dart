import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/tour/app_tour_help_button.dart';
import '../../../../core/tour/app_tour_mixin.dart';
import '../../../../core/tour/app_tour_step.dart';
import '../../../../core/widgets/gradient_scaffold.dart';
import '../cubit/shop_cubit.dart';
import '../shop_categories.dart';
import 'shop_item_entry_screen.dart';

class ShopCategoryScreen extends StatefulWidget {
  const ShopCategoryScreen({super.key});

  @override
  State<ShopCategoryScreen> createState() => _ShopCategoryScreenState();
}

class _ShopCategoryScreenState extends State<ShopCategoryScreen>
    with AppTourMixin {
  // Instance fields, not module-level: a module-level GlobalKey is shared by
  // every ShopCategoryScreen that ever exists, which crashes with "Duplicate
  // GlobalKey" the moment two instances are briefly alive at once (a route
  // transition, or this screen pushed twice) — each instance now owns its
  // own key.
  final _firstCategoryCardKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    startTourOnce(
      tourId: 'shop_category_screen_tour',
      steps: () => [
        AppTourStep(
          targetKey: _firstCategoryCardKey,
          title: 'اختر المتجر',
          description:
              'اضغط على أي فئة زي سوبرماركت لفتح نموذج إضافة المنتجات.',
        ),
      ],
    );
  }

  // Shared by the AppBar's back button and the system back gesture/button
  // below — without also intercepting the latter, swiping back (or the
  // hardware back button) skips this logic entirely and falls through to
  // Flutter's default behavior, which exits the app whenever this screen
  // was reached via context.go (no stack left to pop).
  void _goBack(BuildContext context) {
    if (context.canPop()) {
      context.pop();
    } else {
      context.go('/customer/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) {
        if (!didPop) _goBack(context);
      },
      child: GradientScaffold(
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
            onPressed: () => _goBack(context),
          ),
          actions: [AppTourHelpButton(controller: tourController)],
          title: const Text(
            'تسوق',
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
            padding: const EdgeInsets.symmetric(
              horizontal: 24.0,
              vertical: 16.0,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'اختار متجرك وسيب الباقي علينا',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 24),
                for (final category in kShopCategories) ...[
                  _buildCategoryCard(
                    context,
                    category,
                    key: category == kShopCategories.first
                        ? _firstCategoryCardKey
                        : null,
                  ),
                  const SizedBox(height: 16),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }

  // "اخرى" can match several distinct custom places, so there's no single
  // one to reopen — always starts fresh there. Every other category maps to
  // exactly one cart place by name, so if it's already in the cart this
  // reopens it with what's there instead of starting a blank entry.
  void _openCategory(BuildContext context, String category) {
    if (category == 'اخرى') {
      context.push('/customer/shop/items', extra: category);
      return;
    }
    final cart = context.read<ShopCubit>().state.cart;
    final existingIndex = cart.indexWhere((p) => p.name == category);
    if (existingIndex < 0) {
      context.push('/customer/shop/items', extra: category);
      return;
    }
    context.push(
      '/customer/shop/items',
      extra: ShopItemEntryArgs(
        category: category,
        existingItems: cart[existingIndex].items,
      ),
    );
  }

  Widget _buildCategoryCard(
    BuildContext context,
    ShopCategoryMeta category, {
    Key? key,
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
          onTap: () => _openCategory(context, category.title),
          borderRadius: BorderRadius.circular(16),
          child: Padding(
            padding: const EdgeInsets.all(16),
            child: Flex(
              direction: MediaQuery.textScalerOf(context).scale(16) > 24
                  ? Axis.vertical
                  : Axis.horizontal,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Container(
                  width: 56,
                  height: 56,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryLightTint,
                    shape: BoxShape.circle,
                  ),
                  child: Center(
                    child: category.svg != null
                        ? SvgPicture.asset(
                            category.svg!,
                            width: 28,
                            height: 28,
                            colorFilter: const ColorFilter.mode(
                              AppColors.primaryDark,
                              BlendMode.srcIn,
                            ),
                          )
                        : Icon(
                            category.icon,
                            size: 28,
                            color: AppColors.primaryDark,
                          ),
                  ),
                ),
                const SizedBox(width: 12, height: 12),
                Flexible(
                  flex: MediaQuery.textScalerOf(context).scale(16) > 24 ? 0 : 1,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        category.title,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 16,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        category.subtitle,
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
