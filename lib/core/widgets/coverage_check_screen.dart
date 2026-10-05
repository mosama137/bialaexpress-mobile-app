import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:lottie/lottie.dart';

import '../services/coverage_controller.dart';
import '../theme/app_colors.dart';
import 'gradient_scaffold.dart';

/// Presentation only; the host owns checks, back handling and navigation.
class CoverageCheckScreen extends StatelessWidget {
  const CoverageCheckScreen({
    super.key,
    required this.status,
    required this.onRetry,
    required this.onContinue,
    required this.onSettings,
    this.ordering = false,
  });

  final CoverageStatus status;
  final VoidCallback onRetry;
  final VoidCallback onContinue;
  final Future<void> Function() onSettings;
  final bool ordering;

  @override
  Widget build(BuildContext context) {
    final busy = status == CoverageStatus.checking;
    final allowed =
        status == CoverageStatus.available || status == CoverageStatus.disabled;
    final settings =
        status == CoverageStatus.denied ||
        status == CoverageStatus.deniedForever ||
        status == CoverageStatus.uncertain ||
        (status == CoverageStatus.locationOff &&
            !kIsWeb &&
            defaultTargetPlatform == TargetPlatform.android);
    final (title, icon) = switch (status) {
      CoverageStatus.idle => ('نتحقق من نطاق الخدمة', Icons.radar_rounded),
      CoverageStatus.checking => (
        'نتحقق من موقعك',
        Icons.location_searching_rounded,
      ),
      CoverageStatus.available => (
        'موقعك داخل نطاق الخدمة',
        Icons.where_to_vote_rounded,
      ),
      CoverageStatus.disabled => ('يمكنك المتابعة', Icons.explore_outlined),
      CoverageStatus.outside => (
        'خارج نطاق الخدمة',
        Icons.wrong_location_rounded,
      ),
      CoverageStatus.uncertain => (
        'نحتاج موقعاً أدق',
        Icons.gps_not_fixed_rounded,
      ),
      CoverageStatus.denied => ('نحتاج إذن الموقع', Icons.location_on_outlined),
      CoverageStatus.deniedForever => (
        'إذن الموقع مغلق',
        Icons.location_disabled_rounded,
      ),
      CoverageStatus.locationOff => (
        'خدمات الموقع مغلقة',
        Icons.location_off_outlined,
      ),
      CoverageStatus.locationRequired => (
        'تعذر تحديد موقعك',
        Icons.location_searching_rounded,
      ),
      CoverageStatus.offline => ('تحقق من اتصالك', Icons.wifi_off_rounded),
      CoverageStatus.unavailable => (
        'تعذر فحص التغطية',
        Icons.cloud_off_rounded,
      ),
      CoverageStatus.metadataUnavailable => (
        'تعذر التحقق من التطبيق',
        Icons.phonelink_setup_rounded,
      ),
      CoverageStatus.sessionEnded => (
        'تغيرت الجلسة',
        Icons.account_circle_outlined,
      ),
    };
    final message = switch (status) {
      CoverageStatus.checking =>
        'نستخدم موقعك أثناء استخدام التطبيق للتحقق من حدود منطقة الخدمة.',
      CoverageStatus.available => 'الخدمة متاحة في موقعك الحالي.',
      CoverageStatus.outside =>
        'موقعك الحالي خارج نطاق التغطية 🚚\n'
            'مش متاح حاليًا إرسال طلب جديد من منطقتك، لكن تقدر تكمّل تصفح التطبيق',
      _ => status.message,
    };
    final primaryLabel = allowed
        ? (ordering ? 'متابعة' : 'متابعة التصفح')
        : switch (status) {
            CoverageStatus.denied => 'السماح بالموقع',
            CoverageStatus.idle => 'التحقق من التغطية',
            _ => 'إعادة التحقق',
          };
    const bodyStyle = TextStyle(
      fontFamily: 'Cairo',
      fontSize: 15,
      height: 1.8,
      color: AppColors.textSecondary,
    );
    const buttonStyle = TextStyle(
      fontFamily: 'Cairo',
      fontSize: 16,
      fontWeight: FontWeight.w700,
    );
    final illustration = Icon(icon, size: 80, color: AppColors.primaryDark);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: GradientScaffold(
        body: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 480),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 32,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Center(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 18,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: AppColors.white70,
                              borderRadius: BorderRadius.circular(24),
                              border: Border.all(
                                color: AppColors.primaryLightTint,
                              ),
                            ),
                            child: const Text(
                              'نطاق الخدمة',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13,
                                fontWeight: FontWeight.w700,
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 28),
                        ExcludeSemantics(
                          child: Center(
                            child: SizedBox(
                              width: 216,
                              height: 216,
                              child: busy
                                  ? Lottie.asset(
                                      'assets/lottie/location_check.json',
                                      animate: !MediaQuery.disableAnimationsOf(
                                        context,
                                      ),
                                      repeat: !MediaQuery.disableAnimationsOf(
                                        context,
                                      ),
                                      fit: BoxFit.contain,
                                      errorBuilder:
                                          (context, error, stackTrace) =>
                                              illustration,
                                    )
                                  : Container(
                                      margin: const EdgeInsets.all(12),
                                      padding: const EdgeInsets.all(16),
                                      decoration: BoxDecoration(
                                        shape: BoxShape.circle,
                                        color: AppColors.primaryFaintTint,
                                        border: Border.all(
                                          color: AppColors.primaryLightTint,
                                        ),
                                      ),
                                      child: DecoratedBox(
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: AppColors.white,
                                          boxShadow: const [
                                            BoxShadow(
                                              color: AppColors.primaryShadow,
                                              blurRadius: 24,
                                              offset: Offset(0, 8),
                                            ),
                                          ],
                                        ),
                                        child: illustration,
                                      ),
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 24),
                        Semantics(
                          liveRegion: true,
                          child: Column(
                            children: [
                              Semantics(
                                header: true,
                                child: Text(
                                  title,
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 25,
                                    height: 1.5,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.primaryDeep,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 12),
                              Text(
                                message,
                                textAlign: TextAlign.center,
                                style: bodyStyle,
                              ),
                            ],
                          ),
                        ),
                        const SizedBox(height: 24),
                        Container(
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: AppColors.primaryFaintTint,
                            borderRadius: BorderRadius.circular(20),
                          ),
                          child: const Column(
                            children: [
                              Icon(
                                Icons.privacy_tip_outlined,
                                color: AppColors.primaryDark,
                                size: 22,
                              ),
                              SizedBox(height: 8),
                              Text(
                                'فحص التغطية لا يحدد عنوان التوصيل، ولا يتتبع موقعك في الخلفية.',
                                textAlign: TextAlign.center,
                                style: bodyStyle,
                              ),
                            ],
                          ),
                        ),
                        if (!busy) ...[
                          const SizedBox(height: 28),
                          FilledButton(
                            onPressed: allowed ? onContinue : onRetry,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.primaryDeep,
                              minimumSize: const Size(0, 56),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 14,
                              ),
                              textStyle: buttonStyle,
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(18),
                              ),
                            ),
                            child: Text(
                              primaryLabel,
                              textAlign: TextAlign.center,
                            ),
                          ),
                          if (settings) ...[
                            const SizedBox(height: 12),
                            OutlinedButton(
                              onPressed: onSettings,
                              style: OutlinedButton.styleFrom(
                                foregroundColor: AppColors.primaryDark,
                                side: const BorderSide(
                                  color: AppColors.primaryMuted,
                                ),
                                minimumSize: const Size(0, 52),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 12,
                                ),
                                textStyle: buttonStyle,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(18),
                                ),
                              ),
                              child: Text(
                                status == CoverageStatus.locationOff
                                    ? 'فتح إعدادات الموقع'
                                    : 'فتح إعدادات التطبيق',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                          if (!allowed) ...[
                            const SizedBox(height: 8),
                            TextButton(
                              onPressed: onContinue,
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.textSecondary,
                                minimumSize: const Size(0, 48),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                textStyle: buttonStyle,
                              ),
                              child: Text(
                                ordering ? 'العودة إلى الطلب' : 'متابعة التصفح',
                                textAlign: TextAlign.center,
                              ),
                            ),
                          ],
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
