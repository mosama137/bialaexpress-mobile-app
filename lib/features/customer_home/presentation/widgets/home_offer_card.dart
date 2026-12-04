import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/price_formatter.dart';
import '../../../customer_products/domain/entities/catalog_product.dart';
import '../../../customer_products/presentation/widgets/product_thumbnail.dart';
import '../../../customer_shop/presentation/views/shop_item_entry_screen.dart';
import 'offer_cart_actions.dart';

/// Shared offer product card used in both [HomeOffersSection] (fixed width)
/// and [AllOffersScreen] (flexible grid width).
class HomeOfferCard extends StatelessWidget {
  const HomeOfferCard({
    super.key,
    required this.product,
    required this.quantity,
    required this.isStoreOpen,
    required this.onAdd,
    required this.onIncrement,
    required this.onDecrement,
    this.width,
    this.imageHeight = 135,
  });

  final CatalogProduct product;
  final double quantity;
  final bool isStoreOpen;
  final VoidCallback onAdd;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final double? width;
  final double imageHeight;

  @override
  Widget build(BuildContext context) {
    final categoryTitle = OfferCartActions.categoryTitleFor(product);
    final origPriceStr = product.compareAtPrice ?? product.price;
    final discountPercent = OfferCartActions.discountPercent(product);
    final discountTag = discountPercent != null && discountPercent > 0
        ? 'خصم $discountPercent%'
        : 'عرض خاص';

    return Container(
      width: width,
      clipBehavior: Clip.antiAlias,
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.black.withValues(alpha: 0.04),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: AppColors.transparent,
        child: InkWell(
          onTap: () {
            context.push(
              '/customer/shop/items',
              extra: ShopItemEntryArgs(
                category: categoryTitle,
                existingPlaceName: product.storeName,
              ),
            );
          },
          borderRadius: BorderRadius.circular(16),
          splashColor: AppColors.primaryGlow,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Container(
                height: imageHeight,
                width: double.infinity,
                decoration: const BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.vertical(top: Radius.circular(16)),
                ),
                child: Stack(
                  children: [
                    Positioned.fill(
                      child: ProductThumbnail(
                        imageUrl: product.imgUrl,
                        category: product.category,
                        width: double.infinity,
                        height: double.infinity,
                        borderRadius: 16,
                      ),
                    ),
                    PositionedDirectional(
                      top: 8,
                      start: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 3,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.error,
                          borderRadius: BorderRadius.circular(8),
                          boxShadow: [
                            BoxShadow(
                              color: AppColors.error.withValues(alpha: 0.25),
                              blurRadius: 4,
                              offset: const Offset(0, 1),
                            ),
                          ],
                        ),
                        child: Text(
                          discountTag,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 9.0,
                            fontWeight: FontWeight.bold,
                            color: AppColors.white,
                          ),
                        ),
                      ),
                    ),
                    if (!isStoreOpen)
                      PositionedDirectional(
                        top: 8,
                        end: 8,
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 6,
                            vertical: 2,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.black.withValues(alpha: 0.72),
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: const Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.lock_clock,
                                size: 11,
                                color: AppColors.white,
                              ),
                              SizedBox(width: 3),
                              Text(
                                'مغلق',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 8.5,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.white,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const Divider(height: 1, thickness: 1, color: AppColors.border),
              Expanded(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 10),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            OfferCartActions.storeNameFor(product),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 9.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 3),
                          SizedBox(
                            height: 36,
                            child: Text(
                              product.name,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11.5,
                                fontWeight: FontWeight.bold,
                                color: AppColors.textPrimary,
                                height: 1.25,
                              ),
                            ),
                          ),
                        ],
                      ),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Text(
                                  '${formatPriceValue(product.offerPrice)} ج.م',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.primaryDark,
                                  ),
                                ),
                                if (origPriceStr != null &&
                                    origPriceStr.isNotEmpty)
                                  Text(
                                    '${formatPriceValue(origPriceStr)} ج.م',
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 9.5,
                                      decoration: TextDecoration.lineThrough,
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                              ],
                            ),
                          ),
                          if (quantity <= 0)
                            Tooltip(
                              message:
                                  isStoreOpen ? 'إضافة للسلة' : 'المتجر مغلق حالياً',
                              child: Material(
                                color: AppColors.transparent,
                                child: InkWell(
                                  onTap: onAdd,
                                  borderRadius: BorderRadius.circular(10),
                                  child: Container(
                                    width: 32,
                                    height: 32,
                                    decoration: BoxDecoration(
                                      color: isStoreOpen
                                          ? AppColors.primaryDark
                                          : AppColors.border,
                                      borderRadius: BorderRadius.circular(10),
                                      boxShadow: isStoreOpen
                                          ? [
                                              BoxShadow(
                                                color: AppColors.primaryDark
                                                    .withValues(alpha: 0.25),
                                                blurRadius: 4,
                                                offset: const Offset(0, 2),
                                              ),
                                            ]
                                          : null,
                                    ),
                                    child: Icon(
                                      isStoreOpen
                                          ? Icons.add_shopping_cart_rounded
                                          : Icons.lock_outline_rounded,
                                      size: 17,
                                      color: isStoreOpen
                                          ? AppColors.white
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                              ),
                            )
                          else
                            Container(
                              height: 30,
                              decoration: BoxDecoration(
                                color: AppColors.primaryFaintTint,
                                borderRadius: BorderRadius.circular(8),
                                border: Border.all(
                                  color: AppColors.primaryMuted,
                                ),
                              ),
                              child: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Material(
                                    color: AppColors.transparent,
                                    child: InkWell(
                                      onTap: onDecrement,
                                      borderRadius:
                                          const BorderRadius.horizontal(
                                            right: Radius.circular(8),
                                          ),
                                      child: const SizedBox(
                                        width: 28,
                                        height: 30,
                                        child: Icon(
                                          Icons.remove,
                                          size: 14,
                                          color: AppColors.primaryDark,
                                        ),
                                      ),
                                    ),
                                  ),
                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 4,
                                    ),
                                    child: Text(
                                      formatQuantityValue(quantity),
                                      style: const TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 11.5,
                                        fontWeight: FontWeight.bold,
                                        color: AppColors.primaryDark,
                                      ),
                                    ),
                                  ),
                                  Material(
                                    color: AppColors.transparent,
                                    child: InkWell(
                                      onTap: onIncrement,
                                      borderRadius:
                                          const BorderRadius.horizontal(
                                            left: Radius.circular(8),
                                          ),
                                      child: const SizedBox(
                                        width: 28,
                                        height: 30,
                                        child: Icon(
                                          Icons.add,
                                          size: 14,
                                          color: AppColors.primaryDark,
                                        ),
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                        ],
                      ),
                    ],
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
