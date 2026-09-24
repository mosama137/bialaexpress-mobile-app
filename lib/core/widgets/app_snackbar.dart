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
    ScaffoldMessenger.of(context).hideCurrentSnackBar();
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: AppColors.white,
        elevation: 4,
        margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
        duration: const Duration(seconds: 3),
        content: Directionality(
          textDirection: TextDirection.rtl,
          child: Row(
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
  }
}
