import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../customer_stores/domain/entities/shop_store.dart';
import 'shop_section_card.dart';

class ShopStoreBannerCard extends StatelessWidget {
  const ShopStoreBannerCard({
    super.key,
    required this.bannerKey,
    required this.storeName,
    required this.store,
    required this.isOpen,
    required this.onChangeStore,
  });

  final GlobalKey bannerKey;
  final String storeName;
  final ShopStore? store;
  final bool isOpen;
  final VoidCallback onChangeStore;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Container(
          key: bannerKey,
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(14),
            border: Border.all(
              color: isOpen
                  ? AppColors.primaryMuted.withValues(alpha: 0.5)
                  : AppColors.error.withValues(alpha: 0.5),
            ),
          ),
          child: Row(
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(10),
                child: Container(
                  width: 48,
                  height: 48,
                  color: AppColors.primaryFaintTint,
                  child: (store?.imgUrl != null && store!.imgUrl!.isNotEmpty)
                      ? CachedNetworkImage(
                          imageUrl: store!.imgUrl!,
                          fit: BoxFit.cover,
                          memCacheWidth: 144,
                          memCacheHeight: 144,
                          placeholder: (context, url) => const Center(
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          ),
                          errorWidget: (context, url, error) => const Icon(
                            Icons.storefront_outlined,
                            color: AppColors.primaryDark,
                            size: 24,
                          ),
                        )
                      : const Icon(
                          Icons.storefront_outlined,
                          color: AppColors.primaryDark,
                          size: 24,
                        ),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      storeName,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                        color: AppColors.textPrimary,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Row(
                      children: [
                        StoreStatusDot(isOpen: isOpen),
                        const SizedBox(width: 6),
                        Text(
                          isOpen ? 'مفتوح الآن' : 'مغلق الآن',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: isOpen ? AppColors.success : AppColors.error,
                          ),
                        ),
                        if (store?.openTime != null &&
                            store?.closeTime != null) ...[
                          const SizedBox(width: 6),
                          Text(
                            '(${store!.openTime} - ${store!.closeTime})',
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 10,
                              color: AppColors.textSecondary,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ],
                ),
              ),
              InkWell(
                onTap: onChangeStore,
                borderRadius: BorderRadius.circular(8),
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 8,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primaryFaintTint,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.swap_horiz_rounded,
                        size: 16,
                        color: AppColors.primaryDark,
                      ),
                      SizedBox(width: 4),
                      Text(
                        'تغيير',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 11,
                          fontWeight: FontWeight.bold,
                          color: AppColors.primaryDark,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
        if (!isOpen) ...[
          const SizedBox(height: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: AppColors.error.withValues(alpha: 0.08),
              borderRadius: BorderRadius.circular(10),
              border: Border.all(
                color: AppColors.error.withValues(alpha: 0.3),
              ),
            ),
            child: const Row(
              children: [
                Icon(Icons.info_outline, size: 18, color: AppColors.error),
                SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'المتجر مغلق حالياً — لا يمكن إضافة طلبات إلى السلة الآن',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppColors.error,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
