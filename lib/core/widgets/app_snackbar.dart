import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Unified, RTL-aware snackbar shown for every side-effect notification in
/// the app — replaces ad hoc `ScaffoldMessenger.showSnackBar` calls so every
/// screen looks consistent.
class AppSnackbar {
  AppSnackbar._();

  static void success(BuildContext context, String message) {
    _show(
      context,
      message,
      icon: Icons.check_circle_rounded,
      color: AppColors.primaryDark,
      textColor: AppColors.primaryDark,
    );
  }

  static void error(BuildContext context, String message) {
    _show(context, message, icon: Icons.error_rounded, color: AppColors.error);
  }

  static void _show(
    BuildContext context,
    String message, {
    required IconData icon,
    required Color color,
    Color textColor = AppColors.textPrimary,
  }) {
    // Scaffold removes keyboard insets from the body's MediaQuery.
    final media = MediaQuery.of(Scaffold.maybeOf(context)?.context ?? context);
    final compact =
        media.size.height - media.viewInsets.bottom - media.padding.vertical <
        360;
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: compact ? SnackBarBehavior.fixed : SnackBarBehavior.floating,
        backgroundColor: AppColors.white,
        elevation: 4,
        margin: compact
            ? null
            : const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        duration: const Duration(seconds: 3),
        content: Builder(
          builder: (context) {
            final media = MediaQuery.of(context);
            final availableHeight =
                (media.size.height -
                        media.viewInsets.bottom -
                        media.padding.vertical)
                    .clamp(0.0, double.infinity);
            return ConstrainedBox(
              constraints: BoxConstraints(
                maxHeight: (availableHeight * .2).clamp(0.0, 160.0),
              ),
              child: SingleChildScrollView(
                primary: false,
                child: Directionality(
                  textDirection: TextDirection.rtl,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Icon(icon, color: color, size: 22),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          message,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: textColor,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
