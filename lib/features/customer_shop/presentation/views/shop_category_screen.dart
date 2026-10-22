import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../customer_stores/presentation/cubit/shop_stores_cubit.dart';
import '../cubit/shop_cubit.dart';
import '../shop_categories.dart';
import 'shop_item_entry_screen.dart';

/// Embedded in the home's scroll content, under its shared ShopCubit.
class ShopCategoryGrid extends StatelessWidget {
  const ShopCategoryGrid({super.key, this.firstCardKey, this.cartItemCounts});

  final Key? firstCardKey;

  /// Number of cart rows per category title, shown as a badge on each card.
  /// Null/empty keeps the grid usable outside the customer shell.
  final Map<String, int>? cartItemCounts;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const spacing = 10.0;
          // Keep two columns on small phones; only add columns when cards
          // can be at least 170 logical pixels wide.
          final columns = ((constraints.maxWidth + spacing) / (170 + spacing))
              .floor()
              .clamp(2, 4);
          final itemWidth =
              (constraints.maxWidth - spacing * (columns - 1)) / columns;
          final titleStyle = Theme.of(context).textTheme.bodyMedium!.copyWith(
            fontFamily: 'Cairo',
            fontSize: 15,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryDark,
          );
          final subtitleStyle = Theme.of(context).textTheme.bodyMedium!
              .copyWith(
                fontFamily: 'Cairo',
                fontSize: 12,
                fontWeight: MediaQuery.boldTextOf(context)
                    ? FontWeight.bold
                    : null,
                color: AppColors.textSecondary,
              );
          final measure = TextPainter(
            textDirection: TextDirection.rtl,
            textScaler: MediaQuery.textScalerOf(context),
            locale: Localizations.maybeLocaleOf(context),
          );
          var textHeight = 0.0;
          // Use the tallest complete caption for every card, not just its row.
          // Re-measure when width or accessibility text settings change.
          for (final category in kShopCategories) {
            measure.text = TextSpan(text: category.title, style: titleStyle);
            measure.layout(
              maxWidth: (itemWidth - 20).clamp(0, double.infinity),
            );
            var height = measure.height;
            if (category.subtitle.isNotEmpty) {
              measure.text = TextSpan(
                text: category.subtitle,
                style: subtitleStyle,
              );
              measure.layout(
                maxWidth: (itemWidth - 20).clamp(0, double.infinity),
              );
              height += 3 + measure.height;
            }
            if (height > textHeight) textHeight = height;
          }
          measure.dispose();
          final itemHeight =
              itemWidth / (3 / 2) + 20 + textHeight.ceilToDouble();

          return Wrap(
            spacing: spacing,
            runSpacing: spacing,
            children: [
              for (final category in kShopCategories)
                SizedBox(
                  width: itemWidth,
                  height: itemHeight,
                  child: _buildCategoryCard(
                    context,
                    category,
                    titleStyle: titleStyle,
                    subtitleStyle: subtitleStyle,
                    itemCount: cartItemCounts?[category.title] ?? 0,
                    key: category == kShopCategories.first
                        ? firstCardKey
                        : null,
                  ),
                ),
            ],
          );
        },
      ),
    );
  }

  // "اخرى" can match several distinct custom places, so there's no single
  // one to reopen — always starts fresh there. Categories that have
  // admin-managed store names also always start fresh: the user must pick
  // the store first, so there is no single place to reopen either. Every
  // other category maps to exactly one cart place by name, so if it's
  // already in the cart this reopens it with what's there instead of
  // starting a blank entry.
  void _openCategory(BuildContext context, String category) {
    final storesCubit = context.read<ShopStoresCubit>();
    storesCubit.load();
    final storeNames = storesCubit.state.namesFor(
      shopCategoryMetaFor(category)?.apiCategory,
    );
    if (category == 'اخرى' || storeNames.isNotEmpty) {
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
    required TextStyle titleStyle,
    required TextStyle subtitleStyle,
    required int itemCount,
    Key? key,
  }) {
    return MergeSemantics(
      key: key,
      child: Semantics(
        button: true,
        child: Material(
          color: AppColors.white,
          clipBehavior: Clip.antiAlias,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(14),
            side: const BorderSide(color: AppColors.inactive),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  AspectRatio(
                    aspectRatio: 3 / 2,
                    child: Image.asset(
                      category.imageAsset,
                      fit: BoxFit.cover,
                      excludeFromSemantics: true,
                    ),
                  ),
                  Padding(
                    padding: const EdgeInsets.all(10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(category.title, style: titleStyle),
                        if (category.subtitle.isNotEmpty) ...[
                          const SizedBox(height: 3),
                          Text(category.subtitle, style: subtitleStyle),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
              if (itemCount > 0)
                Positioned(
                  top: 6,
                  left: 6,
                  child: Semantics(
                    label: '$itemCount عناصر في السلة',
                    child: ExcludeSemantics(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.primary,
                          borderRadius: BorderRadius.circular(20),
                          border: Border.all(color: AppColors.white, width: 2),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.black.withValues(alpha: 0.12),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.shopping_bag_outlined,
                              size: 13,
                              color: AppColors.primaryDeep,
                            ),
                            const SizedBox(width: 4),
                            Text(
                              '$itemCount',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                fontWeight: FontWeight.bold,
                                color: AppColors.primaryDeep,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              // Paint ink above the image so the entire card responds visibly.
              Positioned.fill(
                child: Material(
                  color: AppColors.transparent,
                  child: InkWell(
                    onTap: () => _openCategory(context, category.title),
                    splashColor: AppColors.primaryGlow,
                    highlightColor: AppColors.primaryShadow,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
