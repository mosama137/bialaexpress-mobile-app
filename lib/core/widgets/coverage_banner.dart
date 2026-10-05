import 'package:flutter/material.dart';
import 'package:flutter/foundation.dart';

import '../di/injection.dart';
import '../services/coverage_controller.dart';
import '../theme/app_colors.dart';
import 'app_snackbar.dart';

/// Informational only: no route redirects and no blocking of existing orders.
class CoverageBanner extends StatelessWidget {
  const CoverageBanner({super.key, this.showAvailable = true});

  final bool showAvailable;

  @override
  Widget build(BuildContext context) {
    final controller = getIt<CoverageController>();
    return ListenableBuilder(
      listenable: controller,
      builder: (context, _) {
        if (!controller.isCustomer) return const SizedBox.shrink();
        final status = controller.status;
        if ((!showAvailable && status == CoverageStatus.available) ||
            status == CoverageStatus.outside) {
          return const SizedBox.shrink();
        }
        final busy = status == CoverageStatus.checking;
        final allowed =
            status == CoverageStatus.available ||
            status == CoverageStatus.disabled;
        final settings =
            status == CoverageStatus.deniedForever ||
            status == CoverageStatus.denied ||
            (status == CoverageStatus.locationOff &&
                (kIsWeb || defaultTargetPlatform != TargetPlatform.iOS)) ||
            status == CoverageStatus.uncertain;
        return Semantics(
          liveRegion: true,
          child: Container(
            width: double.infinity,
            margin: const EdgeInsets.symmetric(vertical: 8),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: (allowed ? AppColors.primary : AppColors.warning)
                  .withValues(alpha: 0.10),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  status.message,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    color: AppColors.textPrimary,
                  ),
                ),
                if (!allowed && !busy)
                  Wrap(
                    spacing: 8,
                    children: [
                      TextButton(
                        onPressed: () => controller.check(prompt: true),
                        child: const Text('إعادة التحقق'),
                      ),
                      if (settings)
                        TextButton(
                          onPressed: () async {
                            final opened = await controller.openSettings();
                            if (!opened && context.mounted) {
                              AppSnackbar.error(
                                context,
                                'تعذر فتح الإعدادات. افتح إعدادات الموقع للتطبيق يدوياً ثم أعد التحقق.',
                              );
                            }
                          },
                          child: const Text('إعدادات الموقع'),
                        ),
                    ],
                  ),
              ],
            ),
          ),
        );
      },
    );
  }
}
