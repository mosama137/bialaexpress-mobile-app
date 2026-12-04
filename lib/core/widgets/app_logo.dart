import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Shared logo widget — used on Splash, Login, and Register screens.
class AppLogo extends StatelessWidget {
  const AppLogo({super.key});

  @override
  Widget build(BuildContext context) {
    return Transform.rotate(
      angle: 0.052, // ~3 degrees in radians
      child: Container(
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(22),
          boxShadow: [
            BoxShadow(
              color: AppColors.primary.withAlpha(76),
              blurRadius: 24,
              offset: const Offset(0, 8),
            ),
          ],
        ),
        child: ClipRRect(
          borderRadius: BorderRadius.circular(22),
          child: Image.asset(
            'assets/images/logo.webp',
            width: 88,
            height: 88,
            fit: BoxFit.cover,
          ),
        ),
      ),
    );
  }
}
