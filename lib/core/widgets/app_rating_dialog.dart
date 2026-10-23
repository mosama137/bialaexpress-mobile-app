import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import '../di/injection.dart';
import '../network/api_client.dart';
import '../network/api_endpoints.dart';
import '../services/app_rating_service.dart';
import '../services/storage_service.dart';
import '../theme/app_colors.dart';
import 'app_snackbar.dart';

const String _androidPackageId = 'com.express.biala';
const String _iosStoreUrl = 'https://apps.apple.com/eg/app/id6808827771';

/// Shows the shared rating prompt. Used both by the automatic host and the
/// manual "قيّم التطبيق" row on the account screens.
Future<void> showAppRatingDialog(
  BuildContext context, {
  required bool isCustomer,
}) async {
  final service = getIt<AppRatingService>();
  await service.markPromptShown();
  if (!context.mounted) return;

  await showDialog<void>(
    context: context,
    barrierDismissible: true,
    builder: (_) => _AppRatingDialog(service: service, isCustomer: isCustomer),
  );
}

class _AppRatingDialog extends StatefulWidget {
  const _AppRatingDialog({required this.service, required this.isCustomer});

  final AppRatingService service;
  final bool isCustomer;

  @override
  State<_AppRatingDialog> createState() => _AppRatingDialogState();
}

class _AppRatingDialogState extends State<_AppRatingDialog> {
  int _rating = 0;
  bool _openingStore = false;
  bool _openingSupport = false;

  bool get _highRating => _rating >= 4;
  bool get _lowRating => _rating > 0 && _rating < 4;

  String get _subtitle {
    if (_rating == 0) {
      return widget.service.isRated
          ? 'شكراً لتقييمك السابق. تقدر تشاركه على المتجر في أي وقت.'
          : 'اختر تقييمك من 1 إلى 5 نجوم. رأيك يساعدنا نطوّر الخدمة.';
    }
    if (_highRating) {
      return 'يسعدنا إن التجربة عجبتك! شارك تقييمك على المتجر.';
    }
    return 'نأسف إن التجربة مش أحسن حاجة. رأيك يساعدنا نتحسن.';
  }

  Future<void> _openStore() async {
    if (_openingStore) return;
    setState(() => _openingStore = true);
    final opened = await _launchStore();
    if (!mounted) return;
    if (!opened) {
      setState(() => _openingStore = false);
      AppSnackbar.error(
        context,
        'تعذر فتح المتجر. افتح متجر التطبيقات وقيّمنا من هناك.',
      );
      return;
    }
    await widget.service.markRated();
    if (mounted) Navigator.of(context).pop();
  }

  Future<bool> _launchStore() async {
    final isIos = defaultTargetPlatform == TargetPlatform.iOS;
    final webUrl = isIos
        ? _iosStoreUrl
        : 'https://play.google.com/store/apps/details?id=$_androidPackageId';
    try {
      if (!isIos &&
          !kIsWeb &&
          defaultTargetPlatform == TargetPlatform.android) {
        if (await launchUrl(
          Uri.parse('market://details?id=$_androidPackageId'),
          mode: LaunchMode.externalApplication,
        )) {
          return true;
        }
      }
      return await launchUrl(
        Uri.parse(webUrl),
        mode: LaunchMode.externalApplication,
      );
    } catch (_) {
      return false;
    }
  }

  Future<void> _contactSupport() async {
    if (_openingSupport) return;
    setState(() => _openingSupport = true);
    final storage = getIt<StorageService>();
    var phone = storage.getCustomerServicePhone();
    if (phone == null || phone.trim().isEmpty) {
      try {
        final response = await getIt<ApiClient>().dio.get(
          ApiEndpoints.customerService,
        );
        final fetched = response.data['data']['phone'] as String?;
        if (fetched != null && fetched.trim().isNotEmpty) {
          phone = fetched;
          await storage.saveCustomerServicePhone(fetched);
        }
      } catch (_) {
        // Fall through to the unavailable message.
      }
    }
    if (!mounted) return;
    if (phone == null || phone.trim().isEmpty) {
      setState(() => _openingSupport = false);
      AppSnackbar.error(context, 'رقم خدمة العملاء غير متاح حالياً');
      return;
    }
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final international = digits.startsWith('0') ? '2$digits' : digits;
    final opened = await launchUrl(
      Uri.parse('https://wa.me/$international'),
      mode: LaunchMode.externalApplication,
    );
    if (!mounted) return;
    setState(() => _openingSupport = false);
    if (!opened) {
      AppSnackbar.error(context, 'تعذر فتح واتساب');
    }
  }

  Future<void> _dismissForever() async {
    await widget.service.dismissForever();
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        backgroundColor: AppColors.white,
        insetPadding: const EdgeInsets.symmetric(horizontal: 24, vertical: 24),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
        contentPadding: const EdgeInsets.fromLTRB(22, 18, 22, 18),
        content: SingleChildScrollView(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 360),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Row(
                  children: [
                    Container(
                      width: 42,
                      height: 42,
                      decoration: const BoxDecoration(
                        color: AppColors.primaryFaintTint,
                        shape: BoxShape.circle,
                      ),
                      child: const Icon(
                        Icons.star_rounded,
                        color: AppColors.primaryDark,
                        size: 24,
                      ),
                    ),
                    const SizedBox(width: 12),
                    const Expanded(
                      child: Text(
                        'قيّم تجربتك في تطبيق بيلا',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 17,
                          fontWeight: FontWeight.bold,
                          color: AppColors.textPrimary,
                        ),
                      ),
                    ),
                    SizedBox(
                      width: 44,
                      height: 44,
                      child: IconButton(
                        tooltip: 'إغلاق',
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(
                          Icons.close_rounded,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  _subtitle,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13.5,
                    height: 1.5,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    for (var star = 1; star <= 5; star++)
                      Semantics(
                        button: true,
                        selected: star <= _rating,
                        label: '$star نجوم',
                        child: SizedBox(
                          width: 48,
                          height: 52,
                          child: IconButton(
                            tooltip: '$star نجوم',
                            onPressed: () => setState(() => _rating = star),
                            padding: EdgeInsets.zero,
                            icon: AnimatedSwitcher(
                              duration: const Duration(milliseconds: 160),
                              transitionBuilder: (child, animation) =>
                                  ScaleTransition(
                                    scale: animation,
                                    child: child,
                                  ),
                              child: Icon(
                                star <= _rating
                                    ? Icons.star_rounded
                                    : Icons.star_outline_rounded,
                                key: ValueKey(star <= _rating),
                                color: star <= _rating
                                    ? AppColors.warning
                                    : AppColors.neutralDark.withValues(
                                        alpha: 0.35,
                                      ),
                                size: 38,
                              ),
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
                if (_rating > 0) ...[
                  const SizedBox(height: 6),
                  Text(
                    _rating == 1
                        ? 'نجمة واحدة'
                        : _rating == 2
                        ? 'نجمتان'
                        : '$_rating نجوم',
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                ],
                const SizedBox(height: 16),
                if (_highRating)
                  ElevatedButton.icon(
                    onPressed: _openingStore ? null : _openStore,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryDark,
                      foregroundColor: AppColors.white,
                      elevation: 0,
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: _openingStore
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.white,
                            ),
                          )
                        : const Icon(Icons.open_in_new_rounded, size: 18),
                    label: const Text(
                      'قيّم على المتجر',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 15,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                if (_lowRating && widget.isCustomer)
                  OutlinedButton.icon(
                    onPressed: _openingSupport ? null : _contactSupport,
                    style: OutlinedButton.styleFrom(
                      foregroundColor: AppColors.primaryDark,
                      side: const BorderSide(color: AppColors.primary),
                      minimumSize: const Size.fromHeight(52),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(12),
                      ),
                    ),
                    icon: _openingSupport
                        ? const SizedBox(
                            width: 18,
                            height: 18,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.primaryDark,
                            ),
                          )
                        : const Icon(Icons.support_agent_rounded, size: 18),
                    label: const Text(
                      'تواصل مع خدمة العملاء',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 14,
                        fontWeight: FontWeight.bold,
                      ),
                    ),
                  ),
                if (_lowRating && !widget.isCustomer)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 4),
                    child: Text(
                      'شكراً لملاحظتك، هنحاول نتحسن.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 13.5,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                const SizedBox(height: 8),
                Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  spacing: 8,
                  children: [
                    TextButton(
                      onPressed: () => Navigator.of(context).pop(),
                      child: Text(
                        'لاحقاً',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                    TextButton(
                      onPressed: _dismissForever,
                      child: Text(
                        'لا تسألني تاني',
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: AppColors.textSecondary,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
