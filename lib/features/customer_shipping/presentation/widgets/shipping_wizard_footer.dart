import 'package:flutter/material.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_loading_indicator.dart';

/// Sticky compact footer shared by every shipping wizard step.
class ShippingWizardFooter extends StatelessWidget {
  const ShippingWizardFooter({
    super.key,
    required this.summary,
    required this.actionLabel,
    required this.onAction,
    this.onBack,
    this.busy = false,
    this.actionKey,
  });

  final List<Widget> summary;
  final String actionLabel;
  final VoidCallback? onAction;
  final VoidCallback? onBack;
  final bool busy;
  final Key? actionKey;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(top: BorderSide(color: AppColors.border)),
      ),
      child: SafeArea(
        top: false,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (summary.isNotEmpty) ...[
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final row in summary) ...[
                    row,
                    const SizedBox(height: 2),
                  ],
                ],
              ),
              const SizedBox(height: 6),
            ],
            Row(
              children: [
                if (onBack != null) ...[
                  OutlinedButton(
                    onPressed: busy ? null : onBack,
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 48),
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      foregroundColor: AppColors.primaryDark,
                      side: const BorderSide(color: AppColors.primaryMuted),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                      textStyle: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                    child: const Text('السابق'),
                  ),
                  const SizedBox(width: 8),
                ],
                Expanded(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(minHeight: 48),
                    child: ElevatedButton(
                      key: actionKey,
                      onPressed: busy ? null : onAction,
                      style: ElevatedButton.styleFrom(
                        backgroundColor: AppColors.primaryDark,
                        foregroundColor: AppColors.white,
                        disabledBackgroundColor: AppColors.primaryMuted
                            .withValues(alpha: 0.5),
                        disabledForegroundColor: AppColors.white,
                        elevation: 0,
                        minimumSize: const Size.fromHeight(48),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                        textStyle: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                        ),
                      ),
                      child: busy
                          ? const AppLoadingIndicator(
                              color: AppColors.white,
                              size: 20,
                              strokeWidth: 2,
                            )
                          : Text(actionLabel),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Compact label/value row used inside the footer summaries and reviews.
class ShippingSummaryRow extends StatelessWidget {
  const ShippingSummaryRow({
    super.key,
    required this.label,
    required this.value,
    this.emphasized = false,
  });

  final String label;
  final String value;
  final bool emphasized;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Flexible(
          flex: 1,
          child: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: emphasized ? 12 : 11,
              fontWeight: emphasized ? FontWeight.bold : FontWeight.w500,
              color: emphasized
                  ? AppColors.textPrimary
                  : AppColors.textSecondary,
            ),
          ),
        ),
        const SizedBox(width: 8),
        Flexible(
          flex: 2,
          child: Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.end,
            textDirection: TextDirection.rtl,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: emphasized ? 13 : 12,
              fontWeight: emphasized ? FontWeight.bold : FontWeight.w600,
              color: emphasized
                  ? AppColors.primaryDark
                  : AppColors.textPrimary,
            ),
          ),
        ),
      ],
    );
  }
}
