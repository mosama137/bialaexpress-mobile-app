import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:lottie/lottie.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/theme/app_colors.dart';

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _pageController = PageController();
  int _currentIndex = 0;
  double _page = 0;

  final List<OnboardingPageData> _pages = [
    OnboardingPageData(
      title: 'توصيل سريع',
      subtitle: 'نوصلك في أي مكان بسرعة وأمان',
      lottieAsset: 'assets/lottie/onboarding_1.json',
      illustrationColor: AppColors.primary,
    ),
    OnboardingPageData(
      title: 'تسوق من متاجرك المفضلة',
      subtitle: 'اطلب من متاجرك المفضلة وإحنا نوصلها لحد عندك',
      lottieAsset: 'assets/lottie/onboarding_2.json',
      illustrationColor: AppColors.primary,
    ),
    OnboardingPageData(
      title: 'تتبع طلبك',
      subtitle: 'اعرف مكان طلبك لحظة بلحظة لحد ما يوصل',
      lottieAsset: 'assets/lottie/onboarding_3.json',
      illustrationColor: AppColors.primary,
    ),
  ];

  @override
  void initState() {
    super.initState();
    _pageController.addListener(() {
      setState(() => _page = _pageController.page ?? 0);
    });
  }

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onNext() {
    if (_currentIndex < _pages.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 400),
        curve: Curves.easeInOut,
      );
    } else {
      _completeOnboarding();
    }
  }

  void _onSkip() => _completeOnboarding();

  void _completeOnboarding() {
    getIt<StorageService>().setOnboardingCompleted(true);
    context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 600),
            child: Column(
              children: [
                // Top Bar
                Container(
                  constraints: const BoxConstraints(minHeight: 56),
                  padding: const EdgeInsets.symmetric(horizontal: 16),
                  alignment: AlignmentDirectional.centerEnd,
                  child: AnimatedOpacity(
                    duration: const Duration(milliseconds: 250),
                    opacity: _currentIndex < _pages.length - 1 ? 1 : 0,
                    child: TextButton(
                      onPressed: _currentIndex < _pages.length - 1
                          ? _onSkip
                          : null,
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        foregroundColor: AppColors.textSecondary,
                        backgroundColor: AppColors.surface,
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(999),
                        ),
                        padding: const EdgeInsets.symmetric(
                          horizontal: 16,
                          vertical: 8,
                        ),
                      ),
                      child: const Text(
                        'تخطي',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ),
                ),

                // Main Content Area
                Expanded(
                  child: PageView.builder(
                    controller: _pageController,
                    itemCount: _pages.length,
                    onPageChanged: (index) {
                      setState(() => _currentIndex = index);
                    },
                    itemBuilder: (context, index) {
                      final page = _pages[index];
                      return LayoutBuilder(
                        builder: (context, constraints) {
                          // Dynamically adapt illustration bounds relative to viewport height/width
                          final contentWidth = (constraints.maxWidth - 48)
                              .clamp(0.0, double.infinity);
                          final minDimension =
                              constraints.maxWidth < constraints.maxHeight
                              ? constraints.maxWidth
                              : constraints.maxHeight;

                          final baseSize = (minDimension * 0.7)
                              .clamp(0.0, 320.0)
                              .clamp(0.0, contentWidth);

                          final delta = (_page - index).clamp(-1.0, 1.0);
                          final proximity = 1 - delta.abs();
                          final scale = 0.85 + (0.15 * proximity);

                          return SingleChildScrollView(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 24.0,
                            ),
                            child: ConstrainedBox(
                              constraints: BoxConstraints(
                                minHeight: constraints.maxHeight,
                              ),
                              child: Column(
                                mainAxisAlignment:
                                    MainAxisAlignment.spaceEvenly,
                                children: [
                                  // Responsive Illustration Area
                                  Opacity(
                                    opacity: proximity.clamp(0.0, 1.0),
                                    child: Transform.scale(
                                      scale: scale,
                                      child: SizedBox(
                                        width: baseSize,
                                        height: baseSize,
                                        child: Stack(
                                          alignment: Alignment.center,
                                          children: [
                                            // Proportional Ambient Glow
                                            Container(
                                              width: baseSize * 0.8,
                                              height: baseSize * 0.8,
                                              decoration: BoxDecoration(
                                                shape: BoxShape.circle,
                                                gradient: RadialGradient(
                                                  colors: [
                                                    AppColors.primaryGlow,
                                                    AppColors.primaryGlow
                                                        .withAlpha(0),
                                                  ],
                                                ),
                                              ),
                                            ),

                                            // Lottie Illustration
                                            SizedBox(
                                              width: baseSize,
                                              height: baseSize,
                                              child: Lottie.asset(
                                                page.lottieAsset,
                                                fit: BoxFit.contain,
                                              ),
                                            ),

                                            // Relative Floating Elements (Page 1)
                                            if (index == 0) ...[
                                              Positioned(
                                                top: baseSize * 0.1,
                                                right: baseSize * 0.02,
                                                child: Container(
                                                  width: baseSize * 0.11,
                                                  height: 8,
                                                  decoration: BoxDecoration(
                                                    color: AppColors.floatDark,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          999,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                              Positioned(
                                                bottom: baseSize * 0.1,
                                                left: baseSize * 0.02,
                                                child: Container(
                                                  width: baseSize * 0.16,
                                                  height: 8,
                                                  decoration: BoxDecoration(
                                                    color: AppColors.floatLight,
                                                    borderRadius:
                                                        BorderRadius.circular(
                                                          999,
                                                        ),
                                                  ),
                                                ),
                                              ),
                                            ],

                                            // Relative Floating Elements (Page 2)
                                            if (index == 1) ...[
                                              Positioned(
                                                top: baseSize * 0.12,
                                                left: baseSize * 0.05,
                                                child: Container(
                                                  width: baseSize * 0.05,
                                                  height: baseSize * 0.05,
                                                  decoration:
                                                      const BoxDecoration(
                                                        color: AppColors
                                                            .floatAccent,
                                                        shape: BoxShape.circle,
                                                      ),
                                                ),
                                              ),
                                            ],
                                          ],
                                        ),
                                      ),
                                    ),
                                  ),

                                  Padding(
                                    padding: const EdgeInsets.symmetric(
                                      vertical: 24,
                                    ),
                                    child: Column(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        // Title
                                        Text(
                                          page.title,
                                          style: const TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 24,
                                            fontWeight: FontWeight.w800,
                                            color: AppColors.textPrimary,
                                            height: 1.3,
                                          ),
                                          textAlign: TextAlign.center,
                                        ),
                                        const SizedBox(height: 12),

                                        // Subtitle
                                        Padding(
                                          padding: const EdgeInsets.symmetric(
                                            horizontal: 8,
                                          ),
                                          child: Text(
                                            page.subtitle,
                                            style: const TextStyle(
                                              fontFamily: 'Cairo',
                                              fontSize: 15,
                                              color: AppColors.textSecondary,
                                              height: 1.5,
                                            ),
                                            textAlign: TextAlign.center,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),

                // Footer controls
                Padding(
                  padding: const EdgeInsets.fromLTRB(24, 12, 24, 24),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: List.generate(_pages.length, (index) {
                          final isActive = index == _currentIndex;
                          return AnimatedContainer(
                            duration: const Duration(milliseconds: 300),
                            margin: const EdgeInsets.symmetric(horizontal: 4),
                            width: isActive ? 24 : 8,
                            height: 8,
                            decoration: BoxDecoration(
                              color: isActive
                                  ? AppColors.primary
                                  : AppColors.inactive,
                              borderRadius: BorderRadius.circular(999),
                              boxShadow: isActive
                                  ? [
                                      BoxShadow(
                                        color: AppColors.primary.withAlpha(102),
                                        blurRadius: 8,
                                      ),
                                    ]
                                  : null,
                            ),
                          );
                        }),
                      ),
                      const SizedBox(height: 24),

                      // Constrained Button Width for Tablets / Desktop
                      ConstrainedBox(
                        constraints: const BoxConstraints(
                          maxWidth: 400,
                          minHeight: 54,
                        ),
                        child: SizedBox(
                          width: double.infinity,
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              borderRadius: BorderRadius.circular(16),
                              gradient: LinearGradient(
                                colors: [
                                  AppColors.primary,
                                  AppColors.primary.withAlpha(210),
                                ],
                              ),
                              boxShadow: [
                                BoxShadow(
                                  color: AppColors.primary.withAlpha(90),
                                  offset: const Offset(0, 8),
                                  blurRadius: 20,
                                ),
                              ],
                            ),
                            child: ElevatedButton(
                              onPressed: _onNext,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.transparent,
                                foregroundColor: AppColors.primaryDeep,
                                shadowColor: AppColors.transparent,
                                elevation: 0,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: AnimatedSwitcher(
                                duration: const Duration(milliseconds: 200),
                                child: Text(
                                  _currentIndex == _pages.length - 1
                                      ? 'ابدأ الآن'
                                      : 'التالي',
                                  key: ValueKey(
                                    _currentIndex == _pages.length - 1,
                                  ),
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 16,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class OnboardingPageData {
  final String title;
  final String subtitle;
  final String lottieAsset;
  final Color illustrationColor;

  OnboardingPageData({
    required this.title,
    required this.subtitle,
    required this.lottieAsset,
    required this.illustrationColor,
  });
}
