import 'package:flutter/material.dart';

import '../di/injection.dart';
import '../services/order_pressure_controller.dart';
import '../theme/app_colors.dart';

/// Non-blocking notice shown when order volume is high so customers know
/// delivery may take slightly longer than usual.
class OrderPressureBanner extends StatelessWidget {
  const OrderPressureBanner({
    super.key,
    this.margin = EdgeInsets.zero,
  });

  final EdgeInsetsGeometry margin;

  @override
  Widget build(BuildContext context) {
    if (!getIt.isRegistered<OrderPressureController>()) {
      return const SizedBox.shrink();
    }
    final controller = getIt<OrderPressureController>();
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.isBusy) return const SizedBox.shrink();
        return Semantics(
          liveRegion: true,
          child: Container(
            width: double.infinity,
            margin: margin,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
            decoration: BoxDecoration(
              color: AppColors.warning.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(12),
              border: Border.all(
                color: AppColors.warning.withValues(alpha: 0.45),
              ),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Padding(
                  padding: EdgeInsets.only(top: 2),
                  child: Icon(
                    Icons.warning_amber_rounded,
                    color: AppColors.busy,
                    size: 20,
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    controller.message,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12.5,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textPrimary,
                      height: 1.4,
                    ),
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}
