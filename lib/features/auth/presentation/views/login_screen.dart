import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/utils/app_regex.dart';
import '../../../../core/widgets/app_input_decoration.dart';
import '../../../../core/widgets/app_logo.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/auth_form_layout.dart';
import '../cubit/auth_cubit.dart';
import '../cubit/auth_state.dart';
import 'otp_verify_screen.dart';
import 'register_screen.dart';

/// The credential and the three entry steps share one route-scoped cubit.
class LoginScreen extends StatelessWidget {
  const LoginScreen({super.key});

  @override
  Widget build(BuildContext context) => BlocProvider(
    create: (_) => getIt<AuthCubit>(),
    child: BlocConsumer<AuthCubit, AuthState>(
      listener: (context, state) {
        if (state is AuthenticatedAsCustomer) context.go('/customer');
        if (state is AuthenticatedAsDriver) context.go('/driver');
        final message = switch (state) {
          AuthError(:final message) => message,
          OtpSendError(:final message) => message,
          OtpVerifyError(:final message) => message,
          _ => null,
        };
        if (message != null) AppSnackbar.error(context, message);
      },
      builder: (context, state) {
        final cubit = context.read<AuthCubit>();
        if (cubit.needsProfile) return const RegisterScreen();
        if (cubit.phoneNumber != null) {
          return OtpVerifyScreen(phoneNumber: cubit.phoneNumber!);
        }
        return const _PhoneEntry();
      },
    ),
  );
}

class _PhoneEntry extends StatefulWidget {
  const _PhoneEntry();
  @override
  State<_PhoneEntry> createState() => _PhoneEntryState();
}

class _PhoneEntryState extends State<_PhoneEntry> {
  final _phone = TextEditingController();
  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AuthFormLayout(
    children: [
      const Center(child: AppLogo()),
      const SizedBox(height: 56),
      const Text(
        'مرحباً بك',
        textAlign: TextAlign.center,
        style: TextStyle(
          fontFamily: 'Cairo',
          fontSize: 24,
          fontWeight: FontWeight.w700,
        ),
      ),
      const SizedBox(height: 8),
      const Text(
        'أدخل رقم هاتفك للمتابعة عبر واتساب',
        textAlign: TextAlign.center,
        style: TextStyle(fontFamily: 'Cairo', color: AppColors.textSecondary),
      ),
      const SizedBox(height: 40),
      TextField(
        controller: _phone,
        keyboardType: TextInputType.phone,
        textInputAction: TextInputAction.done,
        textDirection: TextDirection.ltr,
        textAlign: TextAlign.right,
        inputFormatters: AppRegex.phoneFormatters(),
        style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
        decoration: appInputDecoration('رقم الهاتف'),
        onSubmitted: (_) => context.read<AuthCubit>().requestOtp(_phone.text),
      ),
      const SizedBox(height: 24),
      SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: () => context.read<AuthCubit>().requestOtp(_phone.text),
          style: ElevatedButton.styleFrom(
            backgroundColor: AppColors.primary,
            foregroundColor: AppColors.primaryDeep,
            padding: const EdgeInsets.symmetric(vertical: 16),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(16),
            ),
            elevation: 0,
          ),
          child: const Text(
            'متابعة',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 16,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ),
    ],
  );
}
