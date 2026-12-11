import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_svg/flutter_svg.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/otp_input_field.dart';
import '../../../../core/widgets/resend_countdown_timer.dart';
import '../cubit/auth_cubit.dart';
import '../cubit/auth_state.dart';

class OtpVerifyScreen extends StatelessWidget {
  final String phoneNumber;

  const OtpVerifyScreen({super.key, required this.phoneNumber});

  static const _whatsAppLogoSvg = '''
<svg viewBox="0 0 32 32" xmlns="http://www.w3.org/2000/svg">
  <path fill="#ffffff" d="M16.004 3C9.377 3 4 8.373 4 15c0 2.386.7 4.61 1.912 6.48L4.5 27.5l6.18-1.62A11.94 11.94 0 0 0 16.004 27C22.63 27 28 21.627 28 15S22.63 3 16.004 3Zm6.965 17.02c-.29.815-1.44 1.5-2.36 1.695-.63.132-1.454.238-4.226-.907-3.55-1.47-5.834-5.075-6.012-5.31-.17-.234-1.44-1.917-1.44-3.658 0-1.74.913-2.6 1.24-2.955.29-.312.63-.39.84-.39.21 0 .42.002.603.011.194.01.454-.074.71.542.29.7.985 2.44 1.07 2.617.086.176.144.383.03.618-.11.234-.166.38-.33.585-.166.205-.348.457-.497.614-.166.176-.34.367-.146.72.194.352.862 1.42 1.85 2.3 1.27 1.132 2.34 1.483 2.694 1.65.353.176.56.146.766-.088.207-.234.882-1.026 1.117-1.377.235-.352.47-.293.792-.176.323.117 2.052.968 2.404 1.144.353.176.588.264.674.41.086.146.086.85-.204 1.665Z"/>
</svg>''';

  static Future<void> _contactSupport(
    BuildContext context,
    String phoneNumber,
  ) async {
    String? phone;
    if (getIt.isRegistered<StorageService>()) {
      phone = getIt<StorageService>().getCustomerServicePhone();
    }
    if ((phone == null || phone.trim().isEmpty) &&
        getIt.isRegistered<ApiClient>()) {
      final dio = getIt<ApiClient>().dio;
      for (final endpoint in [
        ApiEndpoints.publicCustomerService,
        ApiEndpoints.customerService,
      ]) {
        try {
          final response = await dio.get(endpoint);
          final body = response.data;
          final data = body is Map ? body['data'] : null;
          final fetched = data is Map ? data['phone']?.toString() : null;
          if (fetched != null && fetched.trim().isNotEmpty) {
            phone = fetched;
            if (getIt.isRegistered<StorageService>()) {
              await getIt<StorageService>().saveCustomerServicePhone(fetched);
            }
            break;
          }
        } catch (_) {
          // Try next endpoint or fall through to error
        }
      }
    }
    if (!context.mounted) return;
    if (phone == null || phone.trim().isEmpty) {
      AppSnackbar.error(context, 'رقم خدمة العملاء غير متاح حالياً');
      return;
    }
    final digits = phone.replaceAll(RegExp(r'[^0-9]'), '');
    final international = digits.startsWith('0') ? '2$digits' : digits;
    final message = 'مرحباً، لم أتلقَ رسالة الـ OTP لرقم: $phoneNumber';
    final uri = Uri.parse(
      'https://wa.me/$international?text=${Uri.encodeComponent(message)}',
    );
    final opened = await launchUrl(uri, mode: LaunchMode.externalApplication);
    if (!opened && context.mounted) {
      AppSnackbar.error(context, 'تعذر فتح واتساب');
    }
  }

  @override
  Widget build(BuildContext context) {
    return BlocBuilder<AuthCubit, AuthState>(
      builder: (context, state) {
        final cubit = context.read<AuthCubit>();
        final isBusy = cubit.isBusy;
        return PopScope(
          canPop: false,
          onPopInvokedWithResult: (didPop, _) {
            if (!didPop) cubit.restart();
          },
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Scaffold(
              backgroundColor: AppColors.white,
              appBar: AppBar(
                leading: IconButton(
                  onPressed: isBusy ? null : cubit.restart,
                  tooltip: MaterialLocalizations.of(context).backButtonTooltip,
                  icon: const BackButtonIcon(),
                ),
                backgroundColor: AppColors.white,
                elevation: 0,
                toolbarHeight:
                    56 * MediaQuery.textScalerOf(context).scale(14) / 14,
                title: const Text(
                  'تأكيد رقم الهاتف',
                  maxLines: 2,
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.bold,
                  ),
                ),
              ),
              body: SafeArea(
                child: Align(
                  alignment: Alignment.topCenter,
                  child: SingleChildScrollView(
                    padding: const EdgeInsets.all(16),
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxWidth: 480),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const SizedBox(height: 24),
                          Text(
                            state is OtpSending
                                ? 'جارٍ إرسال رمز التحقق عبر رسالة SMS'
                                : state is OtpVerifyError
                                ? state.message
                                : cubit.needsOtpResend
                                ? 'أعد إرسال رمز تحقق جديد بعد انتهاء المهلة'
                                : state is OtpSendError
                                ? 'أدخل رمز التحقق أو أعد الإرسال بعد انتهاء المهلة'
                                : 'ستتلقى رمز التحقق عبر رسالة نصية SMS على رقمك باسم VERIFYX',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14,
                              color: state is OtpVerifyError
                                  ? AppColors.error
                                  : AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 24),
                          Text(phoneNumber, textDirection: TextDirection.ltr),
                          const SizedBox(height: 16),
                          OtpInputField(
                            key: ValueKey(cubit.otpRetryAt),
                            length: 6,
                            enabled: !isBusy && !cubit.needsOtpResend,
                            onCompleted: cubit.verifyOtp,
                          ),
                          const SizedBox(height: 24),
                          ResendCountdownTimer(
                            retryAt: context.read<AuthCubit>().otpRetryAt,
                            enabled: !isBusy,
                            onResend: () => cubit.requestOtp(phoneNumber),
                          ),
                          const SizedBox(height: 16),
                          TextButton.icon(
                            onPressed: isBusy
                                ? null
                                : () => _contactSupport(context, phoneNumber),
                            icon: Container(
                              width: 24,
                              height: 24,
                              decoration: const BoxDecoration(
                                color: AppColors.primaryDark,
                                shape: BoxShape.circle,
                              ),
                              padding: const EdgeInsets.all(5),
                              child: SvgPicture.string(_whatsAppLogoSvg),
                            ),
                            label: const Text(
                              'لم تتلقَ الرسالة؟ تواصل مع الدعم',
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ),
                          if (isBusy)
                            const Padding(
                              padding: EdgeInsets.only(top: 24),
                              child: AppLoadingIndicator(),
                            ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
      },
    );
  }
}
