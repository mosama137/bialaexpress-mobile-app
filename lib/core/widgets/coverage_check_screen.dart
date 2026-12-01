import 'dart:convert';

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
    this.onLeave,
    this.ordering = false,
    this.showLocationGuidance = false,
  });

  final CoverageStatus status;
  final VoidCallback onRetry;
  final VoidCallback onContinue;
  final VoidCallback? onLeave;
  final bool ordering;
  final bool showLocationGuidance;

  static Future<LottieComposition> _decodeLocationAnimation(
    List<int> bytes,
  ) async {
    final json = jsonDecode(utf8.decode(bytes)) as Map<String, dynamic>;
    // Flutter ignores loopOut(); repeat the artwork's keyframed two-second cycle.
    json['op'] = 60;
    return LottieComposition.parseJsonBytes(utf8.encode(jsonEncode(json)));
  }

  @override
  Widget build(BuildContext context) {
    final status = this.status;
    final ordering = this.ordering;
    final showLocationGuidance = this.showLocationGuidance;
    final onRetry = this.onRetry;
    final onContinue = this.onContinue;
    final onLeave = this.onLeave;
    final busy = status == CoverageStatus.checking;
    final allowed =
        status == CoverageStatus.available || status == CoverageStatus.disabled;
    // Closed reception offers no retry: rechecking the location cannot reopen
    // it, so only the dismiss button stays.
    final dismissOnly = status == CoverageStatus.receptionClosed;
    final leave = onLeave ?? onContinue;
    final (title, baseMessage, icon) = switch (status) {
      CoverageStatus.idle => (
        'الخدمة عندك؟',
        'نتأكد من موقعك قبل إرسال الطلب.',
        Icons.radar_rounded,
      ),
      CoverageStatus.checking => (
        'بنشوف الخدمة عندك',
        'لحظات ونتأكد من نطاق التوصيل.',
        Icons.location_searching_rounded,
      ),
      CoverageStatus.available => (
        'بنوصّل لحد عندك',
        'موقعك داخل نطاق الخدمة.',
        Icons.where_to_vote_rounded,
      ),
      CoverageStatus.receptionClosed => (
        'استقبال الطلبات متوقف مؤقتاً',
        'لا يوجد كباتن متاحين الآن، نعتذر عن استقبال طلبك حاليًا. حاول مرة أخرى لاحقًا.',
        Icons.group_off_outlined,
      ),
      CoverageStatus.disabled => (
        'جاهز تبدأ؟',
        'تقدر تتصفح وتطلب دلوقتي.',
        Icons.explore_outlined,
      ),
      CoverageStatus.outside => (
        'خارج نطاق الخدمة',
        'الطلب مش متاح من موقعك الحالي، لكن تقدر تتصفح.',
        Icons.wrong_location_rounded,
      ),
      CoverageStatus.uncertain => (
        'نحتاج موقع أدق',
        ordering
            ? 'جاري إعادة المحاولة تلقائياً... يرجى التواجد في مكان مفتوح.'
            : 'فعّل الموقع الدقيق وجرّب من مكان مفتوح.',
        Icons.gps_not_fixed_rounded,
      ),
      CoverageStatus.denied => (
        'اسمح بالوصول لموقعك',
        'اختار السماح أثناء استخدام التطبيق عشان نحدد التغطية.',
        Icons.location_on_outlined,
      ),
      CoverageStatus.deniedForever => (
        'إذن الموقع مقفول',
        'اسمح بالموقع أثناء الاستخدام من إعدادات التطبيق.',
        Icons.location_disabled_rounded,
      ),
      CoverageStatus.locationOff => (
        'فعّل خدمة الموقع',
        !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
            ? 'من الإعدادات > الخصوصية والأمان > خدمات الموقع.'
            : 'شغّل الموقع من الإعدادات وجرّب تاني.',
        Icons.location_off_outlined,
      ),
      CoverageStatus.locationRequired => (
        'موقعك مش واضح',
        ordering
            ? 'جاري إعادة المحاولة تلقائياً... يرجى التواجد في مكان مفتوح.'
            : 'جرّب تاني من مكان مفتوح.',
        Icons.location_searching_rounded,
      ),
      CoverageStatus.offline => (
        'مفيش اتصال بالإنترنت',
        'اتأكد من اتصالك وجرّب تاني.',
        Icons.wifi_off_rounded,
      ),
      CoverageStatus.unavailable => (
        'الفحص مش متاح دلوقتي',
        'جرّب بعد شوية، أو كمّل التصفح.',
        Icons.cloud_off_rounded,
      ),
      CoverageStatus.metadataUnavailable => (
        'تعذر التحقق من التطبيق',
        'اقفل التطبيق وافتحه تاني، ثم أعد المحاولة.',
        Icons.phonelink_setup_rounded,
      ),
      CoverageStatus.sessionEnded => (
        'الجلسة اتغيّرت',
        'ارجع وافتح الطلب من حسابك الحالي.',
        Icons.account_circle_outlined,
      ),
    };
    final message =
        status == CoverageStatus.checking && ordering && showLocationGuidance
        ? 'يرجى التوجه إلى نافذة تطل على الشارع أو إلى مكان مفتوح لتحسين دقة الموقع. سنواصل المحاولة.'
        : baseMessage;
    final accent = allowed || busy || status == CoverageStatus.idle
        ? AppColors.primaryDark
        : AppColors.busy;
    final illustration = Icon(icon, size: 48, color: accent);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: GradientScaffold(
        body: LayoutBuilder(
          builder: (context, constraints) => SingleChildScrollView(
            child: ConstrainedBox(
              constraints: BoxConstraints(minHeight: constraints.maxHeight),
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 420),
                  child: Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 24,
                      vertical: 24,
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        ExcludeSemantics(
                          child: Center(
                            child: SizedBox(
                              width: busy ? 320 : 168,
                              height: busy ? 240 : 160,
                              child: busy
                                  ? Lottie.asset(
                                      'assets/lottie/Map location on smartphone.json',
                                      decoder: _decodeLocationAnimation,
                                      animate: !MediaQuery.disableAnimationsOf(
                                        context,
                                      ),
                                      repeat: !MediaQuery.disableAnimationsOf(
                                        context,
                                      ),
                                      fit: BoxFit.contain,
                                      // Zoom past the export's empty canvas margins.
                                      frameBuilder:
                                          (context, child, composition) =>
                                              ClipRect(
                                                child: Transform.scale(
                                                  scale: 2,
                                                  child: child,
                                                ),
                                              ),
                                      errorBuilder:
                                          (context, error, stackTrace) =>
                                              Center(child: illustration),
                                    )
                                  : Stack(
                                      alignment: Alignment.center,
                                      children: [
                                        Icon(
                                          Icons.map_rounded,
                                          size: 156,
                                          color: accent.withValues(alpha: 0.12),
                                        ),
                                        Container(
                                          width: 80,
                                          height: 80,
                                          decoration: BoxDecoration(
                                            color: AppColors.white,
                                            borderRadius: BorderRadius.circular(
                                              24,
                                            ),
                                            boxShadow: [
                                              BoxShadow(
                                                color: accent.withValues(
                                                  alpha: 0.12,
                                                ),
                                                blurRadius: 24,
                                                offset: const Offset(0, 8),
                                              ),
                                            ],
                                          ),
                                          child: illustration,
                                        ),
                                      ],
                                    ),
                            ),
                          ),
                        ),
                        const SizedBox(height: 20),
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
                                    fontSize: 24,
                                    height: 1.4,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                              ),
                              const SizedBox(height: 8),
                              Text(
                                message,
                                textAlign: TextAlign.center,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 14,
                                  height: 1.6,
                                  color: AppColors.textSecondary,
                                ),
                              ),
                            ],
                          ),
                        ),
                        if (busy && ordering) ...[
                          const SizedBox(height: 24),
                          TextButton(
                            onPressed: leave,
                            style: TextButton.styleFrom(
                              foregroundColor: AppColors.textSecondary,
                              minimumSize: const Size(0, 48),
                            ),
                            child: const Text(
                              'العودة إلى الطلب',
                              textAlign: TextAlign.center,
                              style: TextStyle(fontFamily: 'Cairo'),
                            ),
                          ),
                        ] else if (!busy) ...[
                          const SizedBox(height: 24),
                          FilledButton(
                            onPressed: allowed
                                ? (ordering ? null : onContinue)
                                : dismissOnly
                                ? leave
                                : onRetry,
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.primary,
                              foregroundColor: AppColors.primaryDeep,
                              minimumSize: const Size(0, 52),
                              padding: const EdgeInsets.symmetric(
                                horizontal: 20,
                                vertical: 12,
                              ),
                              textStyle: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 16,
                                fontWeight: FontWeight.w700,
                              ),
                              shape: RoundedRectangleBorder(
                                borderRadius: BorderRadius.circular(16),
                              ),
                            ),
                            child: Text(
                              allowed
                                  ? (ordering
                                        ? 'جارٍ إرسال الطلب...'
                                        : 'متابعة التصفح')
                                  : dismissOnly
                                  ? (ordering
                                        ? 'العودة إلى الطلب'
                                        : 'متابعة التصفح')
                                  : 'إعادة المحاولة',
                              textAlign: TextAlign.center,
                            ),
                          ),
                          if (!allowed && !dismissOnly)
                            TextButton(
                              onPressed: leave,
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.textSecondary,
                                minimumSize: const Size(0, 48),
                              ),
                              child: Text(
                                ordering ? 'العودة إلى الطلب' : 'متابعة التصفح',
                                textAlign: TextAlign.center,
                                style: const TextStyle(fontFamily: 'Cairo'),
                              ),
                            ),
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
