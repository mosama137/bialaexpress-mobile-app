import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/otp_input_field.dart';
import '../../../../core/widgets/resend_countdown_timer.dart';
import '../cubit/auth_cubit.dart';
import '../cubit/auth_state.dart';

class OtpVerifyScreen extends StatelessWidget {
  final String phoneNumber;

  const OtpVerifyScreen({super.key, required this.phoneNumber});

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
                                ? 'جارٍ إرسال رمز التحقق عبر واتساب'
                                : state is OtpVerifyError
                                ? state.message
                                : cubit.needsOtpResend
                                ? 'أعد إرسال رمز تحقق جديد بعد انتهاء المهلة'
                                : state is OtpSendError
                                ? 'أدخل رمز التحقق أو أعد الإرسال بعد انتهاء المهلة'
                                : 'أدخل الرمز الذي تم إرساله عبر واتساب',
                            textAlign: TextAlign.center,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 14,
                              color: AppColors.textSecondary,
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
