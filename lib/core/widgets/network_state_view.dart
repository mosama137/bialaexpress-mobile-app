import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import 'app_loading_indicator.dart';

enum NetworkViewKind { loading, error, empty }

/// Full-area loading/error/empty placeholder — one consistent look across
/// both apps, replacing the ad-hoc Text/Column states each screen used to
/// roll on its own. For "there IS cached data to show, just flag it as
/// stale", use [CachedDataBanner] above the real content instead — this
/// widget is for when there's nothing else to render.
class NetworkStateView extends StatelessWidget {
  final NetworkViewKind kind;
  final String? message;
  final VoidCallback? onRetry;

  const NetworkStateView({
    super.key,
    required this.kind,
    this.message,
    this.onRetry,
  });

  @override
  Widget build(BuildContext context) {
    final icon = switch (kind) {
      NetworkViewKind.error => Icons.error_outline_rounded,
      NetworkViewKind.empty => Icons.inbox_outlined,
      NetworkViewKind.loading => Icons.hourglass_empty_rounded,
    };
    final color = kind == NetworkViewKind.error
        ? AppColors.error
        : AppColors.textSecondary;

    final content = kind == NetworkViewKind.loading
        ? const AppLoadingIndicator()
        : Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 48, color: color),
                const SizedBox(height: 12),
                Text(
                  message ??
                      (kind == NetworkViewKind.error
                          ? 'حدث خطأ غير متوقع'
                          : 'لا توجد بيانات'),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 15,
                    color: color,
                  ),
                ),
                if (onRetry != null) ...[
                  const SizedBox(height: 16),
                  ElevatedButton(
                    onPressed: onRetry,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primary,
                    ),
                    child: const Text(
                      'إعادة المحاولة',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        color: AppColors.primaryDeep,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          );
    // SliverFillRemaining asks for intrinsic height. Leave both sizing and
    // scrolling to an existing viewport instead of introducing a LayoutBuilder.
    if (Scrollable.maybeOf(context) != null) return Center(child: content);
    return LayoutBuilder(
      builder: (context, constraints) {
        if (!constraints.hasBoundedHeight) return Center(child: content);
        return SingleChildScrollView(
          primary: false,
          child: ConstrainedBox(
            constraints: BoxConstraints(minHeight: constraints.maxHeight),
            child: Center(child: content),
          ),
        );
      },
    );
  }
}
