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
  const ShopCategoryGrid({super.key, this.firstCardKey});

  final Key? firstCardKey;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: LayoutBuilder(
        builder: (context, constraints) {
          const spacing = 12.0;
          // Keep two columns on small phones; only add columns when cards
          // can be at least 180 logical pixels wide.
          final columns = ((constraints.maxWidth + spacing) / (180 + spacing))
              .floor()
              .clamp(2, 4);
          final itemWidth =
              (constraints.maxWidth - spacing * (columns - 1)) / columns;
          final titleStyle = Theme.of(context).textTheme.bodyMedium!.copyWith(
            fontFamily: 'Cairo',
            fontSize: 16,
            fontWeight: FontWeight.bold,
            color: AppColors.primaryDark,
          );
          final subtitleStyle = Theme.of(context).textTheme.bodyMedium!
              .copyWith(
                fontFamily: 'Cairo',
                fontSize: 13,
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
              maxWidth: (itemWidth - 24).clamp(0, double.infinity),
            );
            var height = measure.height;
            if (category.subtitle.isNotEmpty) {
              measure.text = TextSpan(
                text: category.subtitle,
                style: subtitleStyle,
              );
              measure.layout(
                maxWidth: (itemWidth - 24).clamp(0, double.infinity),
              );
              height += 4 + measure.height;
            }
            if (height > textHeight) textHeight = height;
          }
          measure.dispose();
          final itemHeight =
              itemWidth / (3 / 2) + 24 + textHeight.ceilToDouble();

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
            borderRadius: BorderRadius.circular(16),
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
                    padding: const EdgeInsets.all(12),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(category.title, style: titleStyle),
                        if (category.subtitle.isNotEmpty) ...[
                          const SizedBox(height: 4),
                          Text(category.subtitle, style: subtitleStyle),
                        ],
                      ],
                    ),
                  ),
                ],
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
