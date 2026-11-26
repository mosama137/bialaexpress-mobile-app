import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:latlong2/latlong.dart';

import '../services/coverage_controller.dart';
import '../theme/app_colors.dart';
import 'gradient_scaffold.dart';

/// Presentation only; the host owns checks, back handling and navigation.
class CoverageCheckScreen extends StatefulWidget {
  const CoverageCheckScreen({
    super.key,
    required this.status,
    required this.onRetry,
    required this.onContinue,
    this.onLeave,
    this.ordering = false,
    this.latitude,
    this.longitude,
    this.accuracy,
  });

  final CoverageStatus status;
  final VoidCallback onRetry;
  final VoidCallback onContinue;
  final VoidCallback? onLeave;
  final bool ordering;
  final double? latitude;
  final double? longitude;
  final double? accuracy;

  @override
  State<CoverageCheckScreen> createState() => _CoverageCheckScreenState();
}

class _CoverageCheckScreenState extends State<CoverageCheckScreen> {
  static const LatLng _defaultCenter = LatLng(31.1749, 31.3372);
  late final MapController _mapController;
  LatLng? _lastMovedTarget;

  bool get _hasCoordinates =>
      widget.latitude != null && widget.longitude != null;

  LatLng get _target => _hasCoordinates
      ? LatLng(widget.latitude!, widget.longitude!)
      : _defaultCenter;

  @override
  void initState() {
    super.initState();
    _mapController = MapController();
    _lastMovedTarget = _target;
  }

  @override
  void didUpdateWidget(covariant CoverageCheckScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (_hasCoordinates) {
      final next = _target;
      if (_lastMovedTarget == null ||
          _lastMovedTarget!.latitude != next.latitude ||
          _lastMovedTarget!.longitude != next.longitude) {
        _lastMovedTarget = next;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) return;
          _mapController.move(next, 15.5);
        });
      }
    }
  }

  @override
  void dispose() {
    _mapController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final status = widget.status;
    final ordering = widget.ordering;
    final onRetry = widget.onRetry;
    final onContinue = widget.onContinue;
    final onLeave = widget.onLeave;
    final busy = status == CoverageStatus.checking;
    final allowed =
        status == CoverageStatus.available || status == CoverageStatus.disabled;
    final dismissOnly = status == CoverageStatus.receptionClosed;
    final leave = onLeave ?? onContinue;

    final (title, message, icon, badgeLabel) = switch (status) {
      CoverageStatus.idle => (
        'الخدمة عندك؟',
        'نتأكد من موقعك قبل إرسال الطلب.',
        Icons.radar_rounded,
        'استعداد',
      ),
      CoverageStatus.checking => (
        'بنشوف الخدمة عندك',
        'لحظات ونتأكد من موقعك ونطاق التوصيل.',
        Icons.location_searching_rounded,
        'جاري التحديد',
      ),
      CoverageStatus.available => (
        'بنوصّل لحد عندك',
        'تم تحديد موقعك بنجاح والخدمة متاحة في نطاقك.',
        Icons.where_to_vote_rounded,
        'داخل النطاق',
      ),
      CoverageStatus.receptionClosed => (
        'استقبال الطلبات متوقف مؤقتاً',
        'لا يوجد كباتن متاحين الآن، نعتذر عن استقبال طلبك حاليًا. حاول مرة أخرى لاحقًا.',
        Icons.group_off_outlined,
        'مغلق مؤقتاً',
      ),
      CoverageStatus.disabled => (
        'جاهز تبدأ؟',
        'تقدر تتصفح وتطلب دلوقتي.',
        Icons.explore_outlined,
        'متاح',
      ),
      CoverageStatus.outside => (
        'خارج نطاق الخدمة',
        'الطلب مش متاح من موقعك الحالي، لكن تقدر تتصفح.',
        Icons.wrong_location_rounded,
        'خارج النطاق',
      ),
      CoverageStatus.uncertain => (
        'نحتاج موقع أدق',
        ordering
            ? 'جاري إعادة المحاولة تلقائياً... يرجى التواجد في مكان مفتوح.'
            : 'فعّل الموقع الدقيق وجرّب من مكان مفتوح.',
        Icons.gps_not_fixed_rounded,
        'دقة منخفضة',
      ),
      CoverageStatus.denied => (
        'اسمح بالوصول لموقعك',
        'اختار السماح أثناء استخدام التطبيق عشان نحدد التغطية.',
        Icons.location_on_outlined,
        'مطلوب إذن',
      ),
      CoverageStatus.deniedForever => (
        'إذن الموقع مقفول',
        'اسمح بالموقع أثناء الاستخدام من إعدادات التطبيق.',
        Icons.location_disabled_rounded,
        'الإذن مرفوض',
      ),
      CoverageStatus.locationOff => (
        'فعّل خدمة الموقع',
        !kIsWeb && defaultTargetPlatform == TargetPlatform.iOS
            ? 'من الإعدادات > الخصوصية والأمان > خدمات الموقع.'
            : 'شغّل الموقع من الإعدادات وجرّب تاني.',
        Icons.location_off_outlined,
        'الموقع مغلق',
      ),
      CoverageStatus.locationRequired => (
        'موقعك مش واضح',
        ordering
            ? 'جاري إعادة المحاولة تلقائياً... يرجى التواجد في مكان مفتوح.'
            : 'جرّب تاني من مكان مفتوح.',
        Icons.location_searching_rounded,
        'تعذر التحديد',
      ),
      CoverageStatus.offline => (
        'مفيش اتصال بالإنترنت',
        'اتأكد من اتصالك وجرّب تاني.',
        Icons.wifi_off_rounded,
        'لا يوجد اتصال',
      ),
      CoverageStatus.unavailable => (
        'الفحص مش متاح دلوقتي',
        'جرّب بعد شوية، أو كمّل التصفح.',
        Icons.cloud_off_rounded,
        'غير متاح',
      ),
      CoverageStatus.metadataUnavailable => (
        'تعذر التحقق من التطبيق',
        'اقفل التطبيق وافتحه تاني، ثم أعد المحاولة.',
        Icons.phonelink_setup_rounded,
        'خطأ تحقق',
      ),
      CoverageStatus.sessionEnded => (
        'الجلسة اتغيّرت',
        'ارجع وافتح الطلب من حسابك الحالي.',
        Icons.account_circle_outlined,
        'تغيير جلسة',
      ),
    };

    final accent = allowed || busy || status == CoverageStatus.idle
        ? AppColors.primaryDark
        : AppColors.busy;
    final badgeBg = allowed
        ? AppColors.primaryLightTint
        : busy || status == CoverageStatus.idle
        ? AppColors.primaryFaintTint
        : AppColors.busy.withValues(alpha: 0.12);

    return Directionality(
      textDirection: TextDirection.rtl,
      child: GradientScaffold(
        body: SafeArea(
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    // ── Branded Top Bar ─────────────────────────────────────
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 10,
                      ),
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(18),
                        border: Border.all(color: AppColors.border),
                        boxShadow: const [
                          BoxShadow(
                            color: AppColors.primaryShadow,
                            blurRadius: 16,
                            offset: Offset(0, 4),
                          ),
                        ],
                      ),
                      child: Row(
                        children: [
                          Container(
                            width: 38,
                            height: 38,
                            decoration: BoxDecoration(
                              color: AppColors.primaryFaintTint,
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: const Icon(
                              Icons.explore_rounded,
                              color: AppColors.primaryDark,
                              size: 22,
                            ),
                          ),
                          const SizedBox(width: 10),
                          const Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'نطاق التوصيل',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 15,
                                    fontWeight: FontWeight.w800,
                                    color: AppColors.textPrimary,
                                  ),
                                ),
                                Text(
                                  'نتحقق من موقعك لخدمتك بأسرع وقت',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11,
                                    color: AppColors.textSecondary,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 5,
                            ),
                            decoration: BoxDecoration(
                              color: badgeBg,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              badgeLabel,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 11,
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 12),

                    // ── Interactive Branded Map ─────────────────────────────
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(24),
                          border: Border.all(
                            color: allowed
                                ? AppColors.primary
                                : AppColors.border,
                            width: allowed ? 2 : 1.5,
                          ),
                          boxShadow: const [
                            BoxShadow(
                              color: AppColors.primaryShadow,
                              blurRadius: 24,
                              offset: Offset(0, 10),
                            ),
                          ],
                        ),
                        clipBehavior: Clip.antiAlias,
                        child: Stack(
                          children: [
                            FlutterMap(
                              mapController: _mapController,
                              options: MapOptions(
                                initialCenter: _target,
                                initialZoom: _hasCoordinates ? 15.5 : 13.5,
                                minZoom: 5,
                                maxZoom: 18,
                              ),
                              children: [
                                TileLayer(
                                  urlTemplate:
                                      'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
                                  userAgentPackageName: 'com.tawseel.app',
                                ),
                                CircleLayer(
                                  circles: [
                                    CircleMarker(
                                      point: _target,
                                      radius: _hasCoordinates ? 52 : 38,
                                      color: (allowed
                                              ? AppColors.primary
                                              : accent)
                                          .withValues(alpha: 0.16),
                                      borderColor: (allowed
                                              ? AppColors.primaryDark
                                              : accent)
                                          .withValues(alpha: 0.45),
                                      borderStrokeWidth: 2,
                                    ),
                                  ],
                                ),
                                MarkerLayer(
                                  markers: [
                                    Marker(
                                      point: _target,
                                      width: 64,
                                      height: 64,
                                      child: Column(
                                        mainAxisSize: MainAxisSize.min,
                                        children: [
                                          Container(
                                            width: 44,
                                            height: 44,
                                            decoration: BoxDecoration(
                                              color: allowed
                                                  ? AppColors.primary
                                                  : accent,
                                              shape: BoxShape.circle,
                                              border: Border.all(
                                                color: AppColors.white,
                                                width: 3,
                                              ),
                                              boxShadow: const [
                                                BoxShadow(
                                                  color: AppColors.primaryGlow,
                                                  blurRadius: 14,
                                                  spreadRadius: 4,
                                                ),
                                              ],
                                            ),
                                            child: Icon(
                                              allowed
                                                  ? Icons.check_rounded
                                                  : Icons.my_location_rounded,
                                              color: allowed
                                                  ? AppColors.primaryDeep
                                                  : AppColors.white,
                                              size: 22,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),

                            // Recenter button
                            Positioned(
                              left: 12,
                              bottom: 12,
                              child: Material(
                                color: AppColors.white,
                                elevation: 3,
                                shadowColor: AppColors.primaryShadow,
                                borderRadius: BorderRadius.circular(14),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(14),
                                  onTap: () => _mapController.move(
                                    _target,
                                    _hasCoordinates ? 15.5 : 13.5,
                                  ),
                                  child: const Padding(
                                    padding: EdgeInsets.all(10),
                                    child: Icon(
                                      Icons.my_location_rounded,
                                      color: AppColors.primaryDark,
                                      size: 22,
                                    ),
                                  ),
                                ),
                              ),
                            ),

                            // Busy indicator pill on map
                            if (busy)
                              Positioned(
                                top: 12,
                                right: 12,
                                left: 12,
                                child: Center(
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 14,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppColors.white.withValues(
                                        alpha: 0.95,
                                      ),
                                      borderRadius: BorderRadius.circular(999),
                                      border: Border.all(
                                        color: AppColors.primaryLightTint,
                                      ),
                                      boxShadow: const [
                                        BoxShadow(
                                          color: AppColors.primaryShadow,
                                          blurRadius: 12,
                                        ),
                                      ],
                                    ),
                                    child: const Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        SizedBox(
                                          width: 16,
                                          height: 16,
                                          child: CircularProgressIndicator(
                                            strokeWidth: 2.2,
                                            color: AppColors.primaryDark,
                                          ),
                                        ),
                                        SizedBox(width: 8),
                                        Text(
                                          'جاري تحديد موقعك...',
                                          style: TextStyle(
                                            fontFamily: 'Cairo',
                                            fontSize: 12,
                                            fontWeight: FontWeight.w700,
                                            color: AppColors.primaryDark,
                                          ),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // ── Bottom Branded Status & Action Card ─────────────────
                    Container(
                      padding: const EdgeInsets.fromLTRB(18, 16, 18, 16),
                      decoration: BoxDecoration(
                        color: AppColors.white,
                        borderRadius: BorderRadius.circular(24),
                        border: Border.all(color: AppColors.border),
                        boxShadow: const [
                          BoxShadow(
                            color: AppColors.primaryShadow,
                            blurRadius: 20,
                            offset: Offset(0, 6),
                          ),
                        ],
                      ),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          Row(
                            children: [
                              Container(
                                width: 46,
                                height: 46,
                                decoration: BoxDecoration(
                                  color: badgeBg,
                                  borderRadius: BorderRadius.circular(14),
                                ),
                                child: Icon(icon, size: 26, color: accent),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Semantics(
                                  liveRegion: true,
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    children: [
                                      Text(
                                        title,
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 18,
                                          height: 1.3,
                                          fontWeight: FontWeight.w800,
                                          color: AppColors.textPrimary,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        message,
                                        style: const TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 13,
                                          height: 1.5,
                                          color: AppColors.textSecondary,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              ),
                            ],
                          ),
                          if (busy && ordering) ...[
                            const SizedBox(height: 12),
                            TextButton(
                              onPressed: leave,
                              style: TextButton.styleFrom(
                                foregroundColor: AppColors.textSecondary,
                                minimumSize: const Size(0, 44),
                              ),
                              child: const Text(
                                'العودة إلى الطلب',
                                textAlign: TextAlign.center,
                                style: TextStyle(fontFamily: 'Cairo'),
                              ),
                            ),
                          ] else if (!busy) ...[
                            const SizedBox(height: 14),
                            FilledButton(
                              onPressed: allowed
                                  ? onContinue
                                  : dismissOnly
                                  ? leave
                                  : onRetry,
                              style: FilledButton.styleFrom(
                                backgroundColor: AppColors.primary,
                                foregroundColor: AppColors.primaryDeep,
                                minimumSize: const Size(0, 50),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 20,
                                  vertical: 12,
                                ),
                                textStyle: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 15,
                                  fontWeight: FontWeight.w700,
                                ),
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(16),
                                ),
                              ),
                              child: Text(
                                allowed
                                    ? (ordering
                                          ? 'تأكيد وإرسال الطلب'
                                          : 'ابدأ التصفح والطلب')
                                    : dismissOnly
                                    ? (ordering
                                          ? 'العودة إلى الطلب'
                                          : 'متابعة التصفح')
                                    : (status == CoverageStatus.locationOff ||
                                            status ==
                                                CoverageStatus.deniedForever
                                        ? 'تفعيل الموقع'
                                        : 'إعادة المحاولة'),
                                textAlign: TextAlign.center,
                              ),
                            ),
                            if (!allowed && !dismissOnly) ...[
                              const SizedBox(height: 4),
                              TextButton(
                                onPressed: leave,
                                style: TextButton.styleFrom(
                                  foregroundColor: AppColors.textSecondary,
                                  minimumSize: const Size(0, 44),
                                ),
                                child: Text(
                                  ordering
                                      ? 'العودة إلى الطلب'
                                      : 'متابعة التصفح',
                                  textAlign: TextAlign.center,
                                  style: const TextStyle(fontFamily: 'Cairo'),
                                ),
                              ),
                            ],
                          ],
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
