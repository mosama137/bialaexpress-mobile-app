import 'dart:math';
import 'dart:ui';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late AnimationController _dotController;

  @override
  void initState() {
    super.initState();
    _dotController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat();

    // Navigate to onboarding after 2.5 seconds
    Future.delayed(const Duration(milliseconds: 2500), () {
      if (mounted) {
        context.go('/onboarding');
      }
    });
  }

  @override
  void dispose() {
    _dotController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: Stack(
        children: [
          // Decorative Background Element for Depth (Top-Right Blur)
          Positioned(
            right: -64,
            top: -128,
            child: Container(
              width: 256,
              height: 256,
              decoration: const BoxDecoration(
                color: AppColors.primaryShadow,
                shape: BoxShape.circle,
              ),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 32, sigmaY: 32),
                child: Container(color: AppColors.transparent),
              ),
            ),
          ),
          // Decorative Background Element for Depth (Bottom-Left Blur)
          Positioned(
            left: -96,
            bottom: -128,
            child: Container(
              width: 384,
              height: 384,
              decoration: const BoxDecoration(
                color: AppColors.primaryShadow,
                shape: BoxShape.circle,
              ),
              child: BackdropFilter(
                filter: ImageFilter.blur(sigmaX: 32, sigmaY: 32),
                child: Container(color: AppColors.transparent),
              ),
            ),
          ),
          // Main Content
          SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 600),
                child: LayoutBuilder(
                  builder: (context, constraints) => SingleChildScrollView(
                    child: ConstrainedBox(
                      constraints: BoxConstraints(
                        minHeight: constraints.maxHeight,
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 24),
                        child: Column(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const SizedBox(height: 50),
                            // Center Logo and Typography
                            Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                // Logo Area
                                Transform.rotate(
                                  angle: 3 * pi / 180, // Rotate 3 degrees
                                  child: Container(
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(24),
                                      boxShadow: [
                                        BoxShadow(
                                          color: AppColors.primary.withAlpha(
                                            76,
                                          ), // 30% opacity
                                          offset: const Offset(0, 8),
                                          blurRadius: 24,
                                        ),
                                      ],
                                    ),
                                    child: ClipRRect(
                                      borderRadius: BorderRadius.circular(24),
                                      child: Image.asset(
                                        'assets/images/logo.png',
                                        width: 96,
                                        height: 96,
                                        fit: BoxFit.cover,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(height: 32),
                                // Heading Text
                                const Text(
                                  'ع السريع بيلا',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.bold,
                                    fontSize: 57,
                                    color: AppColors.brand,
                                    letterSpacing: -1.425,
                                    height: 1.1,
                                  ),
                                ),
                                const SizedBox(height: 8),
                                // Subtitle
                                const Text(
                                  'الوجهة المستقبلية',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontWeight: FontWeight.w500,
                                    fontSize: 22,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                            // Loading dots at the bottom
                            Padding(
                              padding: const EdgeInsets.only(bottom: 64.0),
                              child: Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                children: List.generate(3, (index) {
                                  return AnimatedBuilder(
                                    animation: _dotController,
                                    builder: (context, child) {
                                      // Create a wave effect using sine wave delayed by index
                                      final double delay = index * 0.4;
                                      final double value =
                                          (sin(
                                                (_dotController.value *
                                                        2 *
                                                        pi) -
                                                    (delay * pi),
                                              ) +
                                              1) /
                                          2;
                                      final double opacity =
                                          0.3 + (0.7 * value);
                                      return Container(
                                        margin: const EdgeInsets.symmetric(
                                          horizontal: 4,
                                        ),
                                        width: 8,
                                        height: 8,
                                        decoration: BoxDecoration(
                                          color: AppColors.primary.withAlpha(
                                            (opacity * 255).round(),
                                          ),
                                          shape: BoxShape.circle,
                                        ),
                                      );
                                    },
                                  );
                                }),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
