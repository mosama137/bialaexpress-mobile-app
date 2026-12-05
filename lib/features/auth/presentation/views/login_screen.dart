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
import 'role_selection_screen.dart';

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
        if (state is AuthenticatedAsStore) context.go('/store/orders');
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
        if (state is RoleSelectionRequired) {
          return RoleSelectionScreen(
            user: state.user,
            onSelectRole: (role) => cubit.selectInitialRole(state.user, role),
          );
        }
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
  bool _confirming = false;

  @override
  void dispose() {
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submitPhone() async {
    if (_confirming) return;
    final cubit = context.read<AuthCubit>();
    final trimmed = _phone.text.trim();
    if (!AppRegex.phone.hasMatch(trimmed) || cubit.hasActiveCooldown) {
      await cubit.requestOtp(trimmed);
      return;
    }
    _confirming = true;
    try {
      final confirmed = await showDialog<bool>(
        context: context,
        builder: (dialogContext) => Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(20),
            ),
            title: const Text(
              'تأكيد رقم الهاتف',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.w700,
                fontSize: 18,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                const Text(
                  'تأكد من صحة رقم هاتفك قبل إرسال رمز التحقق:',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 12),
                Container(
                  padding: const EdgeInsets.symmetric(
                    vertical: 10,
                    horizontal: 14,
                  ),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Text(
                    trimmed,
                    textAlign: TextAlign.center,
                    textDirection: TextDirection.ltr,
                    style: const TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 18,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 1.1,
                      color: AppColors.primaryDeep,
                    ),
                  ),
                ),
                const SizedBox(height: 10),
                const Text(
                  'لا يمكن طلب رمز تحقق جديد من نفس الجهاز قبل مرور 30 دقيقة.',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 12,
                    color: AppColors.textSecondary,
                  ),
                ),
              ],
            ),
            actions: [
              TextButton(
                onPressed: () => Navigator.of(dialogContext).pop(false),
                child: const Text(
                  'تعديل الرقم',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    color: AppColors.textSecondary,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              ElevatedButton(
                onPressed: () => Navigator.of(dialogContext).pop(true),
                style: ElevatedButton.styleFrom(
                  backgroundColor: AppColors.primary,
                  foregroundColor: AppColors.primaryDeep,
                  elevation: 0,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                child: const Text(
                  'إرسال الرمز',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
        ),
      );
      if (confirmed == true && mounted) {
        await cubit.requestOtp(trimmed);
      }
    } finally {
      _confirming = false;
    }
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
        'أدخل رقم هاتفك للمتابعة',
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
        onSubmitted: (_) => _submitPhone(),
      ),
      const SizedBox(height: 24),
      SizedBox(
        width: double.infinity,
        child: ElevatedButton(
          onPressed: _submitPhone,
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
