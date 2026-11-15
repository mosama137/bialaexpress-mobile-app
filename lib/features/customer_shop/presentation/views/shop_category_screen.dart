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
          // Three circles stay readable on narrow phones; wider layouts fit
          // four without letting tablet cells grow beyond the same grid.
          final columns = ((constraints.maxWidth + spacing) / (80 + spacing))
              .floor()
              .clamp(3, 4);
          final itemWidth =
              (constraints.maxWidth - spacing * (columns - 1)) / columns;
          final titleStyle = Theme.of(context).textTheme.bodyMedium!.copyWith(
            fontFamily: 'Cairo',
            fontSize: 13,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryDark,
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
          final itemHeight = itemWidth + 8 + textHeight.ceilToDouble();

          return Wrap(
            spacing: spacing,
            runSpacing: 16,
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

  // "محلات اخرى" can match several distinct custom places, so there's no single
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
    if (category == 'محلات اخرى' || storeNames.isNotEmpty) {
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
    required int itemCount,
    Key? key,
  }) {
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
                padding: const EdgeInsets.symmetric(horizontal: 5.0),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    AspectRatio(
                      aspectRatio: 1,
                      child: Container(
                        decoration: BoxDecoration(
                          color: AppColors.white,
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: AppColors.primaryLightTint,
                            width: 2,
                          ),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.black.withValues(alpha: 0.08),
                              blurRadius: 10,
                              offset: const Offset(0, 3),
                            ),
                          ],
                        ),
                        child: ClipOval(
                          child: Image.asset(
                            category.imageAsset,
                            fit: BoxFit.cover,
                            cacheWidth: 512,
                            filterQuality: FilterQuality.medium,
                            excludeFromSemantics: true,
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: 6),
                    Text(
                      category.title,
                      style: titleStyle,
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
              if (itemCount > 0)
                Positioned(
                  top: 2,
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
              // The entire circle-and-label cell stays an accessible tap target.
              Positioned.fill(
                child: Material(
                  color: AppColors.transparent,
                  child: InkWell(
                    onTap: () => _openCategory(context, category.title),
                    borderRadius: BorderRadius.circular(16),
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
