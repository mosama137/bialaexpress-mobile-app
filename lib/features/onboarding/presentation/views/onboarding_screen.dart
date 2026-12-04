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

  static const List<OnboardingPageData> _pages = [
    OnboardingPageData(
      badge: 'كل متاجر مدينتك في تطبيق واحد',
      badgeIcon: Icons.storefront_rounded,
      title: 'تسوق بسهولة واستفد بالعروض',
      subtitle:
          'سوبرماركت، مطاعم، صيدليات بالروشتة وعروض حصرية يوميًا — واجمع طلباتك من أكتر من محل في سلة واحدة.',
      lottieAsset: 'assets/lottie/onboarding_2.json',
    ),
    OnboardingPageData(
      badge: 'شحن داخلي وخارجي',
      badgeIcon: Icons.local_shipping_outlined,
      title: 'ابعت واستلم شحناتك بسرعة وأمان',
      subtitle:
          'اطلب كابتن لمشاويرك أو ابعت شحنة أو أكتر في نفس الطلب بأسعار واضحة قبل التأكيد.',
      lottieAsset: 'assets/lottie/onboarding_1.json',
    ),
    OnboardingPageData(
      badge: 'توصيل سريع ومتابعة فورية',
      badgeIcon: Icons.bolt_rounded,
      title: 'كابتن في طريقك لحد باب البيت',
      subtitle:
          'تابع حالة طلبك خطوة بخطوة بإشعارات فورية من لحظة التأكيد لحد الاستلام.',
      lottieAsset: 'assets/lottie/onboarding_3.json',
    ),
  ];

  @override
  void dispose() {
    _pageController.dispose();
    super.dispose();
  }

  void _onNext() {
    if (_currentIndex < _pages.length - 1) {
      _pageController.nextPage(
        duration: const Duration(milliseconds: 360),
        curve: Curves.easeOutCubic,
      );
    } else {
      _completeOnboarding();
    }
  }

  void _onPrevious() {
    if (_currentIndex > 0) {
      _pageController.previousPage(
        duration: const Duration(milliseconds: 320),
        curve: Curves.easeOutCubic,
      );
    }
  }

  void _onSkip() => _completeOnboarding();

  void _completeOnboarding() {
    if (getIt.isRegistered<StorageService>()) {
      getIt<StorageService>().setOnboardingCompleted(true);
    }
    context.go('/login');
  }

  @override
  Widget build(BuildContext context) {
    final activePage = _pages[_currentIndex];
    final isLastPage = _currentIndex == _pages.length - 1;

    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: AppColors.primaryFaintTint,
        body: DecoratedBox(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [
                AppColors.primaryFaintTint,
                AppColors.shopSurface,
                AppColors.white,
              ],
              stops: [0.0, 0.55, 1.0],
            ),
          ),
          child: SafeArea(
            bottom: false,
            child: LayoutBuilder(
              builder: (context, viewport) {
                final scaledBody = MediaQuery.textScalerOf(context).scale(14);
                final useScrollableLayout =
                    viewport.maxHeight < 480 || scaledBody > 20;

                // On short/landscape viewports or large accessibility text,
                // scroll the hero and copy together while keeping the top bar
                // and bottom controls pinned and immediately reachable.
                if (useScrollableLayout) {
                  return Center(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 600),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          _OnboardingTopBar(
                            showSkip: !isLastPage,
                            onSkip: _onSkip,
                            compact: true,
                          ),
                          Expanded(
                            child: SingleChildScrollView(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.stretch,
                                children: [
                                  SizedBox(
                                    height: viewport.maxHeight < 420 ? 120 : 168,
                                    child: _buildHeroPager(),
                                  ),
                                  _OnboardingCopySheet(
                                    page: activePage,
                                    currentIndex: _currentIndex,
                                    compact: true,
                                  ),
                                ],
                              ),
                            ),
                          ),
                          _OnboardingPinnedFooter(
                            currentIndex: _currentIndex,
                            totalPages: _pages.length,
                            onNext: _onNext,
                            onPrevious: _onPrevious,
                            compact: true,
                          ),
                        ],
                      ),
                    ),
                  );
                }

                return Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 600),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _OnboardingTopBar(
                          showSkip: !isLastPage,
                          onSkip: _onSkip,
                        ),
                        Expanded(
                          flex: 4,
                          child: _buildHeroPager(),
                        ),
                        Expanded(
                          flex: 5,
                          child: _OnboardingBottomSheet(
                            page: activePage,
                            currentIndex: _currentIndex,
                            totalPages: _pages.length,
                            onNext: _onNext,
                            onPrevious: _onPrevious,
                            allowInternalScroll: true,
                          ),
                        ),
                      ],
                    ),
                  ),
                );
              },
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeroPager() {
    return PageView.builder(
      controller: _pageController,
      itemCount: _pages.length,
      onPageChanged: (index) {
        if (_currentIndex != index) {
          setState(() => _currentIndex = index);
        }
      },
      itemBuilder: (context, index) {
        final page = _pages[index];
        return _OnboardingHeroStage(
          controller: _pageController,
          index: index,
          lottieAsset: page.lottieAsset,
        );
      },
    );
  }
}

class _OnboardingTopBar extends StatelessWidget {
  const _OnboardingTopBar({
    required this.showSkip,
    required this.onSkip,
    this.compact = false,
  });

  final bool showSkip;
  final VoidCallback onSkip;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: EdgeInsets.fromLTRB(16, compact ? 4 : 8, 16, compact ? 2 : 4),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: AppColors.white,
                borderRadius: BorderRadius.circular(999),
                border: Border.all(color: AppColors.primaryLightTint),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primaryDeep.withValues(alpha: 0.05),
                    blurRadius: 10,
                    offset: const Offset(0, 3),
                  ),
                ],
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(8),
                    child: Image.asset(
                      'assets/images/logo.webp',
                      width: 24,
                      height: 24,
                      fit: BoxFit.cover,
                    ),
                  ),
                  const SizedBox(width: 6),
                  const Flexible(
                    child: Text(
                      'ع السريع',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13,
                        fontWeight: FontWeight.w800,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(width: 8),
          AnimatedOpacity(
            duration: const Duration(milliseconds: 220),
            opacity: showSkip ? 1 : 0,
            child: IgnorePointer(
              ignoring: !showSkip,
              child: TextButton(
                onPressed: showSkip ? onSkip : null,
                style: TextButton.styleFrom(
                  minimumSize: const Size(48, 48),
                  foregroundColor: AppColors.textSecondary,
                  backgroundColor: AppColors.white.withValues(alpha: 0.9),
                  side: const BorderSide(color: AppColors.border),
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(999),
                  ),
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 8,
                  ),
                ),
                child: const Text(
                  'تخطي',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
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

class _OnboardingHeroStage extends StatelessWidget {
  const _OnboardingHeroStage({
    required this.controller,
    required this.index,
    required this.lottieAsset,
  });

  final PageController controller;
  final int index;
  final String lottieAsset;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final availWidth = (constraints.maxWidth - 48).clamp(80.0, 300.0);
        final availHeight = (constraints.maxHeight - 20).clamp(80.0, 300.0);
        final maxSide = availWidth < availHeight ? availWidth : availHeight;

        return AnimatedBuilder(
          animation: controller,
          builder: (context, child) {
            final currentPage = controller.hasClients &&
                    controller.position.hasContentDimensions
                ? (controller.page ?? index.toDouble())
                : index.toDouble();
            final delta = (currentPage - index).clamp(-1.0, 1.0);
            final proximity = (1 - delta.abs()).clamp(0.0, 1.0);
            final scale = 0.88 + (0.12 * proximity);

            return Center(
              child: Opacity(
                opacity: 0.4 + (0.6 * proximity),
                child: Transform.scale(scale: scale, child: child),
              ),
            );
          },
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 10),
            child: Container(
              width: maxSide,
              height: maxSide,
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.white.withValues(alpha: 0.78),
                borderRadius: BorderRadius.circular(32),
                border: Border.all(
                  color: AppColors.white,
                  width: 2,
                ),
                boxShadow: [
                  BoxShadow(
                    color: AppColors.primary.withValues(alpha: 0.14),
                    blurRadius: 28,
                    offset: const Offset(0, 12),
                  ),
                ],
              ),
              child: Stack(
                alignment: Alignment.center,
                children: [
                  Container(
                    width: maxSide * 0.72,
                    height: maxSide * 0.72,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          AppColors.primaryGlow,
                          AppColors.primaryGlow.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                  RepaintBoundary(
                    child: SizedBox.expand(
                      child: Lottie.asset(
                        lottieAsset,
                        fit: BoxFit.contain,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}

class _OnboardingCopyContent extends StatelessWidget {
  const _OnboardingCopyContent({
    required this.page,
    required this.currentIndex,
  });

  final OnboardingPageData page;
  final int currentIndex;

  @override
  Widget build(BuildContext context) {
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 240),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: child,
      ),
      child: Column(
        key: ValueKey(currentIndex),
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: 12,
              vertical: 5,
            ),
            decoration: BoxDecoration(
              color: AppColors.primaryFaintTint,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(color: AppColors.primaryLightTint),
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  page.badgeIcon,
                  size: 15,
                  color: AppColors.primaryDark,
                ),
                const SizedBox(width: 6),
                Flexible(
                  child: Text(
                    page.badge,
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 11.5,
                      fontWeight: FontWeight.w700,
                      color: AppColors.primaryDark,
                    ),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 14),
          Text(
            page.title,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 22,
              fontWeight: FontWeight.w800,
              color: AppColors.textPrimary,
              height: 1.3,
            ),
          ),
          const SizedBox(height: 10),
          Text(
            page.subtitle,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              color: AppColors.textSecondary,
              height: 1.55,
            ),
          ),
        ],
      ),
    );
  }
}

class _OnboardingFooterControls extends StatelessWidget {
  const _OnboardingFooterControls({
    required this.currentIndex,
    required this.totalPages,
    required this.onNext,
    required this.onPrevious,
    this.compact = false,
  });

  final int currentIndex;
  final int totalPages;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final isLastPage = currentIndex == totalPages - 1;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // Pill page indicator
        Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: List.generate(totalPages, (index) {
            final isActive = index == currentIndex;
            return AnimatedContainer(
              duration: const Duration(milliseconds: 260),
              curve: Curves.easeOutCubic,
              margin: const EdgeInsets.symmetric(horizontal: 4),
              width: isActive ? 28 : 8,
              height: 8,
              decoration: BoxDecoration(
                color: isActive
                    ? AppColors.primaryDark
                    : AppColors.primaryLightTint,
                borderRadius: BorderRadius.circular(999),
              ),
            );
          }),
        ),
        SizedBox(height: compact ? 10 : 18),
        // Action row (Back button on pages 2-3 + Primary CTA)
        ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 400),
          child: Row(
            children: [
              if (currentIndex > 0) ...[
                Material(
                  color: AppColors.shopSurface,
                  shape: const CircleBorder(),
                  child: Ink(
                    decoration: BoxDecoration(
                      color: AppColors.shopSurface,
                      shape: BoxShape.circle,
                      border: Border.all(color: AppColors.primaryLightTint),
                    ),
                    child: IconButton(
                      key: const Key('onboarding_back_button'),
                      tooltip: 'السابق',
                      onPressed: onPrevious,
                      constraints: BoxConstraints(
                        minWidth: compact ? 48 : 52,
                        minHeight: compact ? 48 : 52,
                      ),
                      icon: const Icon(
                        Icons.arrow_back_rounded,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
              ],
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    borderRadius: BorderRadius.circular(16),
                    boxShadow: [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.35),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ],
                  ),
                  child: ElevatedButton(
                    onPressed: onNext,
                    style: ElevatedButton.styleFrom(
                      elevation: 0,
                      backgroundColor: AppColors.primary,
                      foregroundColor: AppColors.primaryDeep,
                      minimumSize: Size.fromHeight(compact ? 48 : 54),
                      padding: EdgeInsets.symmetric(
                        vertical: compact ? 10 : 14,
                        horizontal: compact ? 16 : 20,
                      ),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(16),
                      ),
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 200),
                      child: Row(
                        key: ValueKey(isLastPage),
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Flexible(
                            child: Text(
                              isLastPage ? 'ابدأ الآن' : 'التالي',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Icon(
                            isLastPage
                                ? Icons.check_circle_outline_rounded
                                : Icons.arrow_forward_rounded,
                            size: 19,
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _OnboardingCopySheet extends StatelessWidget {
  const _OnboardingCopySheet({
    required this.page,
    required this.currentIndex,
    this.compact = false,
  });

  final OnboardingPageData page;
  final int currentIndex;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        compact ? 20 : 24,
        compact ? 12 : 14,
        compact ? 20 : 24,
        compact ? 16 : 20,
      ),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: const Border(
          top: BorderSide(color: AppColors.border),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDeep.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.primaryLightTint,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          SizedBox(height: compact ? 12 : 16),
          _OnboardingCopyContent(
            page: page,
            currentIndex: currentIndex,
          ),
        ],
      ),
    );
  }
}

class _OnboardingPinnedFooter extends StatelessWidget {
  const _OnboardingPinnedFooter({
    required this.currentIndex,
    required this.totalPages,
    required this.onNext,
    required this.onPrevious,
    this.compact = false,
  });

  final int currentIndex;
  final int totalPages;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final bool compact;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(
        compact ? 20 : 24,
        compact ? 8 : 12,
        compact ? 20 : 24,
        (compact ? 10 : 18) + bottomInset,
      ),
      decoration: const BoxDecoration(
        color: AppColors.white,
        border: Border(
          top: BorderSide(color: AppColors.border),
        ),
      ),
      child: _OnboardingFooterControls(
        currentIndex: currentIndex,
        totalPages: totalPages,
        onNext: onNext,
        onPrevious: onPrevious,
        compact: compact,
      ),
    );
  }
}

class _OnboardingBottomSheet extends StatelessWidget {
  const _OnboardingBottomSheet({
    required this.page,
    required this.currentIndex,
    required this.totalPages,
    required this.onNext,
    required this.onPrevious,
    this.allowInternalScroll = false,
  });

  final OnboardingPageData page;
  final int currentIndex;
  final int totalPages;
  final VoidCallback onNext;
  final VoidCallback onPrevious;
  final bool allowInternalScroll;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final copyContent = _OnboardingCopyContent(
      page: page,
      currentIndex: currentIndex,
    );

    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(24, 14, 24, 20 + bottomInset),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: const BorderRadius.vertical(top: Radius.circular(32)),
        border: const Border(
          top: BorderSide(color: AppColors.border),
        ),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDeep.withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, -6),
          ),
        ],
      ),
      child: Column(
        mainAxisSize: allowInternalScroll ? MainAxisSize.max : MainAxisSize.min,
        children: [
          Container(
            width: 40,
            height: 4,
            decoration: BoxDecoration(
              color: AppColors.primaryLightTint,
              borderRadius: BorderRadius.circular(999),
            ),
          ),
          const SizedBox(height: 16),
          if (allowInternalScroll)
            Expanded(
              child: Center(
                child: SingleChildScrollView(
                  child: copyContent,
                ),
              ),
            )
          else
            copyContent,
          const SizedBox(height: 16),
          _OnboardingFooterControls(
            currentIndex: currentIndex,
            totalPages: totalPages,
            onNext: onNext,
            onPrevious: onPrevious,
          ),
        ],
      ),
    );
  }
}

class OnboardingPageData {
  final String badge;
  final IconData badgeIcon;
  final String title;
  final String subtitle;
  final String lottieAsset;

  const OnboardingPageData({
    required this.badge,
    required this.badgeIcon,
    required this.title,
    required this.subtitle,
    required this.lottieAsset,
  });
}
