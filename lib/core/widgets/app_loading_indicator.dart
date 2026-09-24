import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// Adaptive loading spinner — Cupertino tick spinner on iOS/macOS,
/// Material circular ring elsewhere.
///
/// Defaults to [AppColors.primary] so callers don't need to repeat the
/// brand color. Pass `white` explicitly for spinners on a primary-green
/// background (e.g. in-button loading states).
///
/// Uses [Theme.of(context).platform] (not `dart:io` Platform) so widget
/// tests and previews can override the platform.
class AppLoadingIndicator extends StatelessWidget {
  final Color color;
  final double size;
  final double strokeWidth;

  const AppLoadingIndicator({super.key, this.color = AppColors.primary, this.size = 36, this.strokeWidth = 4});

  @override
  Widget build(BuildContext context) {
    final platform = Theme.of(context).platform;
    if (platform == TargetPlatform.iOS || platform == TargetPlatform.android) {
      // Native medium ≈ 10, large ≈ 14 — clamp so brand-green ticks keep
      // system proportions instead of the oversized size/2-2.
      final radius = (size / 2 - 4).clamp(8.0, 12.0);
      return SizedBox(
        width: size,
        height: size,
        child: CupertinoActivityIndicator(color: color, radius: radius),
      );
    }
    return SizedBox(
      width: size,
      height: size,
      child: CupertinoActivityIndicator(color: color, radius: size / 2 - 4),
    );
  }
}
