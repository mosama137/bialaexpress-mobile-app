import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/price_formatter.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../customer_products/domain/entities/catalog_product.dart';
import '../../../customer_products/presentation/widgets/product_thumbnail.dart';

class CatalogProductCard extends StatelessWidget {
  final CatalogProduct product;
  final String category;
  final double quantity;
  final bool isStoreOpen;
  final VoidCallback onAdd;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;

  const CatalogProductCard({
    super.key,
    required this.product,
    required this.category,
    required this.quantity,
    this.isStoreOpen = true,
    required this.onAdd,
    required this.onIncrement,
    required this.onDecrement,
  });

  @override
  Widget build(BuildContext context) {
    final hasActiveOffer = product.isOfferActive;

    return Container(
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: ProductThumbnail(
                    imageUrl: product.imgUrl,
                    category: category,
                    width: double.infinity,
                    height: double.infinity,
                    borderRadius: 12,
                  ),
                ),
                if (hasActiveOffer)
                  PositionedDirectional(
                    top: 0,
                    start: 0,
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 2,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.error,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: const Text(
                        'عرض',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 10,
                          fontWeight: FontWeight.bold,
                          color: AppColors.white,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 6),
          Text(
            product.name,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 11.5,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
              height: 1.2,
            ),
          ),
          const SizedBox(height: 4),
          if (hasActiveOffer)
            Row(
              children: [
                if (product.price != null && product.price!.isNotEmpty) ...[
                  Text(
                    formatPriceValue(product.price),
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      color: AppColors.textSecondary,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                Text(
                  '${formatPriceValue(product.offerPrice)} ج.م',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.error,
                  ),
                ),
              ],
            )
          else if (product.price != null && product.price!.isNotEmpty)
            Row(
              children: [
                if (product.compareAtPrice != null &&
                    product.compareAtPrice!.isNotEmpty) ...[
                  Text(
                    formatPriceValue(product.compareAtPrice),
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      color: AppColors.textSecondary,
                      decoration: TextDecoration.lineThrough,
                    ),
                  ),
                  const SizedBox(width: 4),
                ],
                Text(
                  '${formatPriceValue(product.price)} ج.م',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    fontWeight: FontWeight.bold,
                    color: AppColors.primaryDark,
                  ),
                ),
              ],
            )
          else
            const Text(
              'السعر يحدد عند التجميع',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 10,
                color: AppColors.textSecondary,
                fontStyle: FontStyle.italic,
              ),
            ),
          const SizedBox(height: 8),
          if (quantity <= 0)
            SizedBox(
              height: 32,
              child: ElevatedButton(
                onPressed: isStoreOpen
                    ? onAdd
                    : () => AppSnackbar.error(
                        context,
                        'المتجر مغلق حالياً ولا يمكن إضافة منتجات',
                      ),
                style: ElevatedButton.styleFrom(
                  backgroundColor: isStoreOpen
                      ? AppColors.primaryDark
                      : AppColors.border,
                  foregroundColor: isStoreOpen
                      ? AppColors.white
                      : AppColors.textSecondary,
                  padding: EdgeInsets.zero,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(10),
                  ),
                  elevation: 0,
                ),
                child: Icon(
                  isStoreOpen
                      ? Icons.add_shopping_cart_rounded
                      : Icons.lock_outline_rounded,
                  size: 17,
                ),
              ),
            )
          else
            Container(
              height: 32,
              decoration: BoxDecoration(
                color: AppColors.primaryFaintTint,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: AppColors.primaryMuted),
              ),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  IconButton(
                    icon: const Icon(
                      Icons.remove,
                      size: 16,
                      color: AppColors.primaryDark,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    onPressed: onDecrement,
                  ),
                  Text(
                    formatQuantityValue(quantity),
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.primaryDark,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(
                      Icons.add,
                      size: 16,
                      color: AppColors.primaryDark,
                    ),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(
                      minWidth: 32,
                      minHeight: 32,
                    ),
                    onPressed: onIncrement,
                  ),
                ],
              ),
            ),
        ],
      ),
    );
  }
}
