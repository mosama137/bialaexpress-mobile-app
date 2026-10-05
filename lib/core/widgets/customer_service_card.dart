import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';
import '../di/injection.dart';
import '../network/api_client.dart';
import '../network/api_endpoints.dart';
import '../services/storage_service.dart';
import '../theme/app_colors.dart';

/// Displays the support phone number, offline-first: shows the last cached
/// number instantly (from [StorageService]), then refreshes it from
/// `GET /client/cusomer-service` and updates the cache.
class CustomerServiceCard extends StatefulWidget {
  const CustomerServiceCard({super.key});

  @override
  State<CustomerServiceCard> createState() => _CustomerServiceCardState();
}

class _CustomerServiceCardState extends State<CustomerServiceCard> {
  String? _phone;
  bool _isLoading = true;
  bool _hasError = false;

  @override
  void initState() {
    super.initState();
    final cached = getIt<StorageService>().getCustomerServicePhone();
    if (cached != null) {
      _phone = cached;
      _isLoading = false;
    }
    _load();
  }

  Future<void> _load() async {
    try {
      final response = await getIt<ApiClient>().dio.get(
        ApiEndpoints.customerService,
      );
      final phone = response.data['data']['phone'] as String?;
      if (phone != null) {
        await getIt<StorageService>().saveCustomerServicePhone(phone);
      }
      if (!mounted) return;
      setState(() {
        _phone = phone ?? _phone;
        _isLoading = false;
        _hasError = _phone == null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isLoading = false;
        _hasError = _phone == null;
      });
    }
  }

  static Future<void> _call(String phoneNumber) =>
      launchUrl(Uri(scheme: 'tel', path: phoneNumber));

  static const _whatsAppLogoSvg = '''
<svg viewBox="0 0 32 32" xmlns="http://www.w3.org/2000/svg">
  <path fill="#ffffff" d="M16.004 3C9.377 3 4 8.373 4 15c0 2.386.7 4.61 1.912 6.48L4.5 27.5l6.18-1.62A11.94 11.94 0 0 0 16.004 27C22.63 27 28 21.627 28 15S22.63 3 16.004 3Zm6.965 17.02c-.29.815-1.44 1.5-2.36 1.695-.63.132-1.454.238-4.226-.907-3.55-1.47-5.834-5.075-6.012-5.31-.17-.234-1.44-1.917-1.44-3.658 0-1.74.913-2.6 1.24-2.955.29-.312.63-.39.84-.39.21 0 .42.002.603.011.194.01.454-.074.71.542.29.7.985 2.44 1.07 2.617.086.176.144.383.03.618-.11.234-.166.38-.33.585-.166.205-.348.457-.497.614-.166.176-.34.367-.146.72.194.352.862 1.42 1.85 2.3 1.27 1.132 2.34 1.483 2.694 1.65.353.176.56.146.766-.088.207-.234.882-1.026 1.117-1.377.235-.352.47-.293.792-.176.323.117 2.052.968 2.404 1.144.353.176.588.264.674.41.086.146.086.85-.204 1.665Z"/>
</svg>''';

  /// Converts a local Egyptian number (01XXXXXXXXX) to the international
  /// digits WhatsApp's `wa.me` deep link expects (20 1XXXXXXXXX).
  static Future<void> _openWhatsApp(String phoneNumber) {
    final digits = phoneNumber.replaceAll(RegExp(r'[^0-9]'), '');
    final international = digits.startsWith('0') ? '2$digits' : digits;
    return launchUrl(
      Uri.parse('https://wa.me/$international'),
      mode: LaunchMode.externalApplication,
    );
  }

  @override
  Widget build(BuildContext context) {
    final actions = !_hasError && _phone != null
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              IconButton(
                tooltip: 'واتساب',
                onPressed: () => _openWhatsApp(_phone!),
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryDark,
                    shape: BoxShape.circle,
                  ),
                  padding: const EdgeInsets.all(8),
                  child: SvgPicture.string(_whatsAppLogoSvg),
                ),
              ),
              const SizedBox(width: 8),
              IconButton(
                tooltip: 'اتصال',
                onPressed: () => _call(_phone!),
                padding: const EdgeInsets.all(6),
                constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
                icon: Container(
                  width: 36,
                  height: 36,
                  decoration: const BoxDecoration(
                    color: AppColors.primaryGlow,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    Icons.call_rounded,
                    color: AppColors.primaryDark,
                    size: 18,
                  ),
                ),
              ),
            ],
          )
        : null;
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact =
            constraints.maxWidth <
            200 + 120 * MediaQuery.textScalerOf(context).scale(14) / 14;
        return Container(
          width: double.infinity,
          padding: const EdgeInsets.all(16.0),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(12),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(10),
                    decoration: const BoxDecoration(
                      color: AppColors.background,
                      shape: BoxShape.circle,
                    ),
                    child: const Icon(
                      Icons.support_agent_rounded,
                      color: AppColors.primaryDark,
                      size: 20,
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Text(
                          'خدمة العملاء',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 11,
                            color: AppColors.textSecondary,
                          ),
                        ),
                        const SizedBox(height: 3),
                        if (_isLoading)
                          const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: AppColors.primaryDark,
                            ),
                          )
                        else
                          Text(
                            _hasError ? 'تعذر تحميل رقم خدمة العملاء' : _phone!,
                            textDirection: _hasError ? null : TextDirection.ltr,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14,
                              fontWeight: FontWeight.bold,
                              color: _hasError
                                  ? AppColors.error
                                  : AppColors.textPrimary,
                            ),
                          ),
                      ],
                    ),
                  ),
                  if (!compact && actions != null) actions,
                ],
              ),
              if (compact && actions != null) ...[
                const SizedBox(height: 8),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: actions,
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
