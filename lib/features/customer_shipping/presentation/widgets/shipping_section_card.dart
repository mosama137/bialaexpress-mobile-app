import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Compact card matching the shop/category surfaces: 12 padding, 14 radius,
/// small Cairo titles and an optional trailing action.
class ShippingSectionCard extends StatelessWidget {
  const ShippingSectionCard({
    super.key,
    required this.title,
    required this.children,
    this.icon,
    this.trailing,
    this.highlighted = true,
  });

  final String title;
  final List<Widget> children;
  final IconData? icon;
  final Widget? trailing;
  final bool highlighted;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: highlighted ? AppColors.primaryFaintTint : AppColors.white,
        borderRadius: BorderRadius.circular(14),
        border: highlighted ? null : Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              if (icon != null) ...[
                Icon(icon, size: 18, color: AppColors.primaryDark),
                const SizedBox(width: 6),
              ],
              Expanded(
                child: Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              if (trailing != null) ...[
                const SizedBox(width: 6),
                trailing!,
              ],
            ],
          ),
          const SizedBox(height: 10),
          ...children,
        ],
      ),
    );
  }
}
