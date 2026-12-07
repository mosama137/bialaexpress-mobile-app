import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/price_formatter.dart';
import '../../../customer_products/presentation/widgets/product_thumbnail.dart';
import '../../data/models/store_models.dart';

enum _ProductMenuAction { edit, offer, removeOffer, delete }

/// Formats an offer expiration date concisely in Arabic.
String formatOfferExpiryShort(DateTime expiresAt) {
  final now = DateTime.now();
  final diff = expiresAt.difference(now);
  if (diff.isNegative) return 'منتهي';
  if (diff.inHours < 24) return 'ينتهي اليوم';
  if (diff.inDays == 1) return 'ينتهي غداً';
  if (diff.inDays <= 7) return 'خلال ${diff.inDays} أيام';
  return 'حتى ${expiresAt.day}/${expiresAt.month}';
}

/// Sleek 2-column grid product card tailored for store owners.
class StoreProductGridCard extends StatelessWidget {
  final StoreProductModel product;
  final VoidCallback onEdit;
  final VoidCallback onManageOffer;
  final VoidCallback onDeleteOffer;
  final VoidCallback onDelete;
  final ValueChanged<bool> onToggleActive;

  const StoreProductGridCard({
    super.key,
    required this.product,
    required this.onEdit,
    required this.onManageOffer,
    required this.onDeleteOffer,
    required this.onDelete,
    required this.onToggleActive,
  });

  @override
  Widget build(BuildContext context) {
    final discountPct = product.discountPercent;
    final discountLabel = discountPct != null ? 'خصم $discountPct%' : 'عرض';

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: product.isActive ? 1.0 : 0.78,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(
            color: !product.isActive
                ? AppColors.errorBorder
                : product.hasActiveOffer
                ? AppColors.primary.withValues(alpha: 0.45)
                : AppColors.border,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.black.withValues(alpha: 0.04),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // Product image area with floating badges
            SizedBox(
              height: 122,
              child: Stack(
                children: [
                  Positioned.fill(
                    child: Container(
                      color: AppColors.surface,
                      child: ProductThumbnail(
                        imageUrl: product.imgUrl,
                        category: product.category,
                        width: double.infinity,
                        height: double.infinity,
                        borderRadius: 0,
                        fit: BoxFit.cover,
                        enableFullScreenOnTap: true,
                        fullScreenTitle: product.name,
                      ),
                    ),
                  ),
                  if (!product.isActive)
                    Positioned.fill(
                      child: IgnorePointer(
                        child: ColoredBox(
                          color: AppColors.black.withValues(alpha: 0.22),
                        ),
                      ),
                    ),
                  // Top-start badge (Discount or Inactive)
                  PositionedDirectional(
                    top: 8,
                    start: 8,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        if (product.hasActiveOffer)
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.error,
                              borderRadius: BorderRadius.circular(8),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.error.withValues(
                                    alpha: 0.28,
                                  ),
                                  blurRadius: 5,
                                  offset: const Offset(0, 1),
                                ),
                              ],
                            ),
                            child: Text(
                              discountLabel,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppColors.white,
                              ),
                            ),
                          ),
                        if (!product.isActive) ...[
                          if (product.hasActiveOffer) const SizedBox(height: 4),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 3,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.black.withValues(alpha: 0.72),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Text(
                              'موقوف',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                                color: AppColors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                  // Top-end compact actions menu
                  PositionedDirectional(
                    top: 6,
                    end: 6,
                    child: _ProductOverflowButton(
                      product: product,
                      onEdit: onEdit,
                      onManageOffer: onManageOffer,
                      onDeleteOffer: onDeleteOffer,
                      onDelete: onDelete,
                      filledBackdrop: true,
                    ),
                  ),
                  // Bottom-start expiry badge if offer has expiry
                  if (product.hasActiveOffer && product.offerExpiresAt != null)
                    PositionedDirectional(
                      bottom: 6,
                      start: 8,
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2,
                        ),
                        decoration: BoxDecoration(
                          color: AppColors.white.withValues(alpha: 0.94),
                          borderRadius: BorderRadius.circular(8),
                          border: Border.all(
                            color: product.isOfferExpiringSoon
                                ? AppColors.busy.withValues(alpha: 0.5)
                                : AppColors.border,
                          ),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              Icons.schedule_rounded,
                              size: 11,
                              color: product.isOfferExpiringSoon
                                  ? AppColors.busy
                                  : AppColors.olive,
                            ),
                            const SizedBox(width: 3),
                            Text(
                              formatOfferExpiryShort(product.offerExpiresAt!),
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 9.5,
                                fontWeight: FontWeight.bold,
                                color: product.isOfferExpiringSoon
                                    ? AppColors.busy
                                    : AppColors.textSecondary,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                ],
              ),
            ),

            const Divider(height: 1, color: AppColors.border),

            // Body: info + price
            Expanded(
              child: InkWell(
                onTap: onEdit,
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(10, 8, 10, 6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      if (product.subcategoryName != null &&
                          product.subcategoryName!.isNotEmpty)
                        Container(
                          margin: const EdgeInsets.only(bottom: 4),
                          padding: const EdgeInsets.symmetric(
                            horizontal: 7,
                            vertical: 1,
                          ),
                          decoration: BoxDecoration(
                            color: AppColors.shopSurface,
                            borderRadius: BorderRadius.circular(6),
                          ),
                          child: Text(
                            product.subcategoryName!,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 10,
                              fontWeight: FontWeight.w600,
                              color: AppColors.olive,
                            ),
                          ),
                        ),
                      Text(
                        product.name,
                        maxLines: 2,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                          height: 1.28,
                        ),
                      ),
                      const Spacer(),
                      _ProductPriceDisplay(product: product, compact: true),
                    ],
                  ),
                ),
              ),
            ),

            const Divider(height: 1, color: AppColors.border),

            // Bottom quick action bar: offer pill + active toggle
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Material(
                      color: product.hasActiveOffer
                          ? AppColors.error.withValues(alpha: 0.1)
                          : AppColors.primaryFaintTint,
                      borderRadius: BorderRadius.circular(10),
                      child: InkWell(
                        onTap: onManageOffer,
                        borderRadius: BorderRadius.circular(10),
                        child: Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              Icon(
                                Icons.local_offer_outlined,
                                size: 14,
                                color: product.hasActiveOffer
                                    ? AppColors.errorDark
                                    : AppColors.primaryDark,
                              ),
                              const SizedBox(width: 4),
                              Flexible(
                                child: Text(
                                  product.hasActiveOffer
                                      ? 'تعديل العرض'
                                      : 'إضافة عرض',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: product.hasActiveOffer
                                        ? AppColors.errorDark
                                        : AppColors.primaryDark,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 4),
                  SizedBox(
                    height: 30,
                    child: Transform.scale(
                      scale: 0.78,
                      alignment: AlignmentDirectional.centerEnd,
                      child: Switch.adaptive(
                        value: product.isActive,
                        activeTrackColor: AppColors.primary,
                        activeThumbColor: AppColors.white,
                        materialTapTargetSize: MaterialTapTargetSize.shrinkWrap,
                        onChanged: (v) {
                          HapticFeedback.selectionClick();
                          onToggleActive(v);
                        },
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Upgraded horizontal compact product card for List view.
class StoreProductListCard extends StatelessWidget {
  final StoreProductModel product;
  final VoidCallback onEdit;
  final VoidCallback onManageOffer;
  final VoidCallback onDeleteOffer;
  final VoidCallback onDelete;
  final ValueChanged<bool> onToggleActive;

  const StoreProductListCard({
    super.key,
    required this.product,
    required this.onEdit,
    required this.onManageOffer,
    required this.onDeleteOffer,
    required this.onDelete,
    required this.onToggleActive,
  });

  @override
  Widget build(BuildContext context) {
    final discountPct = product.discountPercent;

    return AnimatedOpacity(
      duration: const Duration(milliseconds: 200),
      opacity: product.isActive ? 1.0 : 0.78,
      child: Container(
        decoration: BoxDecoration(
          color: AppColors.white,
          borderRadius: BorderRadius.circular(16),
          border: Border.all(
            color: !product.isActive
                ? AppColors.errorBorder
                : product.hasActiveOffer
                ? AppColors.primary.withValues(alpha: 0.4)
                : AppColors.border,
          ),
          boxShadow: [
            BoxShadow(
              color: AppColors.black.withValues(alpha: 0.035),
              blurRadius: 10,
              offset: const Offset(0, 3),
            ),
          ],
        ),
        child: Column(
          children: [
            InkWell(
              onTap: onEdit,
              borderRadius: const BorderRadius.vertical(
                top: Radius.circular(16),
              ),
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    // 84x84 framed thumbnail with discount overlay
                    SizedBox(
                      width: 84,
                      height: 84,
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Container(
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(12),
                                border: Border.all(color: AppColors.border),
                              ),
                              child: ProductThumbnail(
                                imageUrl: product.imgUrl,
                                category: product.category,
                                size: 84,
                                borderRadius: 11,
                                fit: BoxFit.cover,
                                enableFullScreenOnTap: true,
                                fullScreenTitle: product.name,
                              ),
                            ),
                          ),
                          if (product.hasActiveOffer)
                            PositionedDirectional(
                              top: 4,
                              start: 4,
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 6,
                                  vertical: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: AppColors.error,
                                  borderRadius: BorderRadius.circular(6),
                                ),
                                child: Text(
                                  discountPct != null
                                      ? '-$discountPct%'
                                      : 'عرض',
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 9.5,
                                    fontWeight: FontWeight.bold,
                                    color: AppColors.white,
                                  ),
                                ),
                              ),
                            ),
                          if (!product.isActive)
                            Positioned.fill(
                              child: IgnorePointer(
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: AppColors.black.withValues(
                                      alpha: 0.35,
                                    ),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  alignment: Alignment.center,
                                  child: const Text(
                                    'موقوف',
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: AppColors.white,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            product.name,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14.5,
                              fontWeight: FontWeight.bold,
                              color: AppColors.textPrimary,
                              height: 1.28,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Wrap(
                            spacing: 6,
                            runSpacing: 4,
                            children: [
                              if (product.subcategoryName != null &&
                                  product.subcategoryName!.isNotEmpty)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: AppColors.shopSurface,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    product.subcategoryName!,
                                    style: const TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.w600,
                                      color: AppColors.olive,
                                    ),
                                  ),
                                ),
                              if (product.hasActiveOffer &&
                                  product.offerExpiresAt != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 7,
                                    vertical: 1.5,
                                  ),
                                  decoration: BoxDecoration(
                                    color: product.isOfferExpiringSoon
                                        ? AppColors.busy.withValues(alpha: 0.12)
                                        : AppColors.background,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    formatOfferExpiryShort(
                                      product.offerExpiresAt!,
                                    ),
                                    style: TextStyle(
                                      fontFamily: 'Cairo',
                                      fontSize: 10.5,
                                      fontWeight: FontWeight.bold,
                                      color: product.isOfferExpiringSoon
                                          ? AppColors.busy
                                          : AppColors.textSecondary,
                                    ),
                                  ),
                                ),
                            ],
                          ),
                          const SizedBox(height: 8),
                          _ProductPriceDisplay(product: product, compact: false),
                        ],
                      ),
                    ),
                    const SizedBox(width: 6),
                    Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Transform.scale(
                          scale: 0.85,
                          child: Switch.adaptive(
                            value: product.isActive,
                            activeTrackColor: AppColors.primary,
                            activeThumbColor: AppColors.white,
                            materialTapTargetSize:
                                MaterialTapTargetSize.shrinkWrap,
                            onChanged: (v) {
                              HapticFeedback.selectionClick();
                              onToggleActive(v);
                            },
                          ),
                        ),
                        Text(
                          product.isActive ? 'متاح' : 'موقوف',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 10,
                            fontWeight: FontWeight.bold,
                            color: product.isActive
                                ? AppColors.primaryDark
                                : AppColors.error,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),

            const Divider(height: 1, color: AppColors.border),

            // Clean pill action strip
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
              child: Row(
                children: [
                  _ActionPillButton(
                    icon: Icons.edit_outlined,
                    label: 'تعديل',
                    backgroundColor: AppColors.background,
                    foregroundColor: AppColors.textPrimary,
                    onTap: onEdit,
                  ),
                  const SizedBox(width: 8),
                  _ActionPillButton(
                    icon: Icons.local_offer_outlined,
                    label: product.hasActiveOffer ? 'تعديل العرض' : 'إضافة عرض',
                    backgroundColor: product.hasActiveOffer
                        ? AppColors.error.withValues(alpha: 0.1)
                        : AppColors.primaryFaintTint,
                    foregroundColor: product.hasActiveOffer
                        ? AppColors.errorDark
                        : AppColors.primaryDark,
                    onTap: onManageOffer,
                  ),
                  const Spacer(),
                  _ProductOverflowButton(
                    product: product,
                    onEdit: onEdit,
                    onManageOffer: onManageOffer,
                    onDeleteOffer: onDeleteOffer,
                    onDelete: onDelete,
                    filledBackdrop: false,
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _ProductPriceDisplay extends StatelessWidget {
  final StoreProductModel product;
  final bool compact;

  const _ProductPriceDisplay({required this.product, required this.compact});

  @override
  Widget build(BuildContext context) {
    if (product.hasActiveOffer) {
      return Wrap(
        spacing: 6,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '${formatPriceValue(product.offerPrice)} ج.م',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: compact ? 13.5 : 15,
              fontWeight: FontWeight.bold,
              color: AppColors.errorDark,
            ),
          ),
          if (product.price != null && product.price!.trim().isNotEmpty)
            Text(
              '${formatPriceValue(product.price)} ج.م',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: compact ? 11 : 12,
                decoration: TextDecoration.lineThrough,
                color: AppColors.olive,
              ),
            ),
        ],
      );
    }

    if (product.hasValidPrice) {
      return Wrap(
        spacing: 6,
        runSpacing: 2,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            '${formatPriceValue(product.price)} ج.م',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: compact ? 13.5 : 15,
              fontWeight: FontWeight.bold,
              color: AppColors.primaryDark,
            ),
          ),
          if (product.compareAtPriceValue != null &&
              product.compareAtPriceValue! > (product.priceValue ?? 0))
            Text(
              '${formatPriceValue(product.compareAtPrice)} ج.م',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: compact ? 11 : 12,
                decoration: TextDecoration.lineThrough,
                color: AppColors.olive,
              ),
            ),
        ],
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
      decoration: BoxDecoration(
        color: AppColors.background,
        borderRadius: BorderRadius.circular(6),
      ),
      child: const Text(
        'بدون سعر',
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 11,
          fontWeight: FontWeight.w600,
          color: AppColors.olive,
        ),
      ),
    );
  }
}

class _ActionPillButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final Color backgroundColor;
  final Color foregroundColor;
  final VoidCallback onTap;

  const _ActionPillButton({
    required this.icon,
    required this.label,
    required this.backgroundColor,
    required this.foregroundColor,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: backgroundColor,
      borderRadius: BorderRadius.circular(10),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(10),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 6),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 15, color: foregroundColor),
              const SizedBox(width: 5),
              Text(
                label,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: foregroundColor,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProductOverflowButton extends StatelessWidget {
  final StoreProductModel product;
  final VoidCallback onEdit;
  final VoidCallback onManageOffer;
  final VoidCallback onDeleteOffer;
  final VoidCallback onDelete;
  final bool filledBackdrop;

  const _ProductOverflowButton({
    required this.product,
    required this.onEdit,
    required this.onManageOffer,
    required this.onDeleteOffer,
    required this.onDelete,
    required this.filledBackdrop,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_ProductMenuAction>(
      tooltip: 'خيارات المنتج',
      padding: EdgeInsets.zero,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      color: AppColors.white,
      onSelected: (action) {
        switch (action) {
          case _ProductMenuAction.edit:
            onEdit();
          case _ProductMenuAction.offer:
            onManageOffer();
          case _ProductMenuAction.removeOffer:
            onDeleteOffer();
          case _ProductMenuAction.delete:
            onDelete();
        }
      },
      itemBuilder: (_) => [
        const PopupMenuItem(
          value: _ProductMenuAction.edit,
          child: Row(
            children: [
              Icon(Icons.edit_outlined, size: 18, color: AppColors.textPrimary),
              SizedBox(width: 10),
              Text(
                'تعديل المنتج',
                style: TextStyle(fontFamily: 'Cairo', fontSize: 13),
              ),
            ],
          ),
        ),
        PopupMenuItem(
          value: _ProductMenuAction.offer,
          child: Row(
            children: [
              const Icon(
                Icons.local_offer_outlined,
                size: 18,
                color: AppColors.primaryDark,
              ),
              const SizedBox(width: 10),
              Text(
                product.hasActiveOffer ? 'تعديل العرض' : 'إضافة عرض',
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
              ),
            ],
          ),
        ),
        if (product.hasActiveOffer)
          const PopupMenuItem(
            value: _ProductMenuAction.removeOffer,
            child: Row(
              children: [
                Icon(
                  Icons.money_off_csred_outlined,
                  size: 18,
                  color: AppColors.busy,
                ),
                SizedBox(width: 10),
                Text(
                  'إلغاء العرض',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    color: AppColors.busy,
                  ),
                ),
              ],
            ),
          ),
        const PopupMenuDivider(),
        const PopupMenuItem(
          value: _ProductMenuAction.delete,
          child: Row(
            children: [
              Icon(
                Icons.delete_outline_rounded,
                size: 18,
                color: AppColors.error,
              ),
              SizedBox(width: 10),
              Text(
                'حذف المنتج',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  color: AppColors.error,
                ),
              ),
            ],
          ),
        ),
      ],
      child: Container(
        width: 30,
        height: 30,
        decoration: BoxDecoration(
          color: filledBackdrop
              ? AppColors.white.withValues(alpha: 0.92)
              : AppColors.background,
          borderRadius: BorderRadius.circular(10),
          boxShadow: filledBackdrop
              ? [
                  BoxShadow(
                    color: AppColors.black.withValues(alpha: 0.08),
                    blurRadius: 4,
                    offset: const Offset(0, 1),
                  ),
                ]
              : null,
        ),
        child: const Icon(
          Icons.more_vert_rounded,
          size: 18,
          color: AppColors.textPrimary,
        ),
      ),
    );
  }
}
