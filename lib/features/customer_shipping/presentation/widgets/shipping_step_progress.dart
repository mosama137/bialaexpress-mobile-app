import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';

/// Thin top progress line plus a compact "step x of y" caption.
class ShippingStepProgress extends StatelessWidget {
  const ShippingStepProgress({
    super.key,
    required this.current,
    required this.total,
    required this.title,
  });

  /// One-based current step.
  final int current;
  final int total;
  final String title;

  @override
  Widget build(BuildContext context) {
    final value = (current / total).clamp(0.0, 1.0);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(99),
          child: LinearProgressIndicator(
            value: value,
            minHeight: 4,
            backgroundColor: AppColors.primaryLightTint,
            valueColor: const AlwaysStoppedAnimation<Color>(
              AppColors.primaryDark,
            ),
          ),
        ),
        const SizedBox(height: 8),
        Row(
          children: [
            Text(
              'الخطوة $current من $total',
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontSize: 11,
                fontWeight: FontWeight.w600,
                color: AppColors.textSecondary,
              ),
            ),
            const Spacer(),
            Flexible(
              child: Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                textAlign: TextAlign.left,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 12,
                  fontWeight: FontWeight.bold,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
          ],
        ),
      ],
    );
  }
}
