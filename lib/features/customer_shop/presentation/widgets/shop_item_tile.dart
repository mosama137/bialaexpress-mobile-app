import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../customer_products/presentation/widgets/product_thumbnail.dart';
import '../cubit/shop_state.dart';

class ShopItemTile extends StatelessWidget {
  const ShopItemTile({
    super.key,
    required this.item,
    required this.category,
    required this.onIncrement,
    required this.onDecrement,
    required this.onDelete,
    this.margin = const EdgeInsets.only(bottom: 8),
  });

  final ShopItem item;
  final String category;
  final VoidCallback onIncrement;
  final VoidCallback onDecrement;
  final VoidCallback onDelete;
  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: margin,
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final stacked =
              constraints.maxWidth < 430 ||
              MediaQuery.textScalerOf(context).scale(16) > 22;
          final details = Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                item.name,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: AppColors.textPrimary,
                ),
              ),
              const SizedBox(height: 4),
              Row(
                children: [
                  Text(
                    '${item.formattedQuantity} ${item.unit}',
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  if (item.isPrescription) ...[
                    const SizedBox(width: 8),
                    const Text(
                      '(اضغط على الصورة للتكبير)',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 10,
                        color: AppColors.primaryDark,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ] else if (item.subtotal != null) ...[
                    const SizedBox(width: 8),
                    Text(
                      '(${item.subtotal!.toStringAsFixed(2)} ج.م)',
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ] else ...[
                    const SizedBox(width: 8),
                    Text(
                      '(السعر يحدد عند التجميع)',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 10,
                        color: Colors.amber.shade800,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
            ],
          );
          final thumbnail = ProductThumbnail(
            imageUrl: item.imgUrl,
            category: category,
            enableFullScreenOnTap: true,
            fullScreenTitle: item.name,
          );
          final remove = ShopCircleAction(
            icon: Icons.delete_outline_rounded,
            tooltip: 'حذف المنتج',
            onPressed: onDelete,
            backgroundColor: AppColors.error.withValues(alpha: 0.08),
            foregroundColor: AppColors.error,
          );
          final controls = item.isPrescription
              ? const SizedBox.shrink()
              : Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    ShopCircleAction(
                      icon: Icons.add_rounded,
                      tooltip: 'زيادة الكمية',
                      onPressed: onIncrement,
                    ),
                    const SizedBox(width: 4),
                    ShopCircleAction(
                      icon: Icons.remove_rounded,
                      tooltip: 'تقليل الكمية',
                      onPressed: onDecrement,
                    ),
                  ],
                );
          if (stacked && !item.isPrescription) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    remove,
                    const SizedBox(width: 6),
                    thumbnail,
                    const SizedBox(width: 8),
                    Expanded(child: details),
                  ],
                ),
                const SizedBox(height: 6),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: controls,
                ),
              ],
            );
          }
          return Row(
            children: [
              remove,
              const SizedBox(width: 6),
              thumbnail,
              const SizedBox(width: 8),
              Expanded(child: details),
              const SizedBox(width: 6),
              controls,
            ],
          );
        },
      ),
    );
  }
}

class ShopCircleAction extends StatelessWidget {
  const ShopCircleAction({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.backgroundColor = AppColors.primaryLightTint,
    this.foregroundColor = AppColors.primaryDark,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback onPressed;
  final Color backgroundColor;
  final Color foregroundColor;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 48,
      height: 48,
      child: IconButton(
        tooltip: tooltip,
        onPressed: onPressed,
        style: IconButton.styleFrom(
          padding: EdgeInsets.zero,
          minimumSize: const Size(48, 48),
          maximumSize: const Size(48, 48),
          tapTargetSize: MaterialTapTargetSize.shrinkWrap,
          backgroundColor: AppColors.transparent,
          foregroundColor: foregroundColor,
        ),
        icon: Container(
          width: 32,
          height: 32,
          decoration: BoxDecoration(
            color: backgroundColor,
            shape: BoxShape.circle,
          ),
          child: Icon(icon, size: 16),
        ),
      ),
    );
  }
}
