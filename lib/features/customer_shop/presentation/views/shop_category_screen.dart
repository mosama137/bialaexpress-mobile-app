import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../customer_stores/presentation/cubit/shop_stores_cubit.dart';
import '../../../customer_stores/presentation/cubit/shop_stores_state.dart';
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
          const spacing = 6.0;
          const columns = 4;
          final itemWidth =
              (constraints.maxWidth - spacing * (columns - 1)) / columns;
          const circleSize = 60.0;
          final titleStyle = Theme.of(context).textTheme.bodyMedium!.copyWith(
            fontFamily: 'Cairo',
            fontSize: 11.5,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryDark,
            height: 1.2,
          );
          final measure = TextPainter(
            textDirection: TextDirection.rtl,
            textScaler: MediaQuery.textScalerOf(context),
            locale: Localizations.maybeLocaleOf(context),
          );
          var textHeight = 0.0;
          // Reserve the tallest complete title for every item, including at
          // accessibility text scales, so rows remain aligned without clipping.
          for (final category in kShopCategories) {
            measure.text = TextSpan(text: category.title, style: titleStyle);
            measure.layout(maxWidth: itemWidth);
            if (measure.height > textHeight) textHeight = measure.height;
          }
          measure.dispose();
          final itemHeight = circleSize + 5 + textHeight.ceilToDouble();

          return Wrap(
            spacing: spacing,
            runSpacing: 8,
            children: [
              for (final category in kShopCategories)
                SizedBox(
                  width: itemWidth,
                  height: itemHeight,
                  child: _buildCategoryCard(
                    context,
                    category,
                    titleStyle: titleStyle,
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

  void _openCategory(BuildContext context, String category) {
    if (category == 'محلات اخرى') {
      context.push(
        '/customer/shop/items',
        extra: ShopItemEntryArgs(
          category: category,
          initialEntryMode: ShopEntryMode.freeOrder,
        ),
      );
      return;
    }

    final meta = shopCategoryMetaFor(category);
    final storesCubit = context.read<ShopStoresCubit>();
    if (storesCubit.state.status == ShopStoresStatus.loaded) {
      final stores = storesCubit.state.storesFor(meta?.apiCategory);
      if (stores.isEmpty) {
        // If there are no stores registered in this category, directly open free order mode
        context.push(
          '/customer/shop/items',
          extra: ShopItemEntryArgs(
            category: category,
            initialEntryMode: ShopEntryMode.freeOrder,
          ),
        );
        return;
      }
    }

    // For all predefined shop categories with stores (or while loading), open the store selection page ("عايز تشتري منين؟")
    context.push('/customer/shop/stores', extra: category);
  }

  Widget _buildCategoryCard(
    BuildContext context,
    ShopCategoryMeta category, {
    required TextStyle titleStyle,
    required int itemCount,
    Key? key,
  }) {
    const circleSize = 60.0;
    return MergeSemantics(
      key: key,
      child: Semantics(
        button: true,
        child: Material(
          color: AppColors.transparent,
          child: Stack(
            fit: StackFit.expand,
            clipBehavior: Clip.none,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 2.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.center,
                  children: [
                    SizedBox(
                      width: circleSize,
                      height: circleSize,
                      child: Stack(
                        clipBehavior: Clip.none,
                        children: [
                          Container(
                            width: circleSize,
                            height: circleSize,
                            decoration: BoxDecoration(
                              color: AppColors.white,
                              shape: BoxShape.circle,
                              border: Border.all(
                                color: AppColors.primaryLightTint,
                                width: 1.5,
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.black.withValues(alpha: 0.08),
                                  blurRadius: 8,
                                  offset: const Offset(0, 2),
                                ),
                              ],
                            ),
                            child: ClipOval(
                              child: Image.asset(
                                category.imageAsset,
                                fit: BoxFit.cover,
                                cacheWidth: 256,
                                filterQuality: FilterQuality.medium,
                                excludeFromSemantics: true,
                              ),
                            ),
                          ),
                          if (itemCount > 0)
                            Positioned(
                              top: -2,
                              left: -4,
                              child: Semantics(
                                label: '$itemCount عناصر في السلة',
                                child: ExcludeSemantics(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.primary,
                                      borderRadius: BorderRadius.circular(16),
                                      border: Border.all(
                                        color: AppColors.white,
                                        width: 1.5,
                                      ),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppColors.black
                                              .withValues(alpha: 0.12),
                                          blurRadius: 4,
                                          offset: const Offset(0, 1),
                                        ),
                                      ],
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        const Icon(
                                          Icons.shopping_bag_outlined,
                                          size: 11,
                                          color: AppColors.primaryDeep,
                                        ),
                                        const SizedBox(width: 3),
                                        Text(
                                          '$itemCount',
                                          style: const TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 10,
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
                        ],
                      ),
                    ),
                    const SizedBox(height: 5),
                    Text(
                      category.title,
                      style: titleStyle,
                      textAlign: TextAlign.center,
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ),
              ),
              // The entire circle-and-label cell stays an accessible tap target.
              Positioned.fill(
                child: Material(
                  color: AppColors.transparent,
                  child: InkWell(
                    onTap: () => _openCategory(context, category.title),
                    borderRadius: BorderRadius.circular(14),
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
