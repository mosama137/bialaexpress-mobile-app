import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/api_endpoints.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_input_decoration.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_logo.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/auth_form_layout.dart';
import '../../../../core/widgets/webview_screen.dart';
import '../cubit/auth_cubit.dart';

class RegisterScreen extends StatefulWidget {
  const RegisterScreen({super.key});
  @override
  State<RegisterScreen> createState() => _RegisterScreenState();
}

class _RegisterScreenState extends State<RegisterScreen> {
  final _name = TextEditingController();
  final _address = TextEditingController();
  bool _consent = false;

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_consent) {
      AppSnackbar.error(context, 'برجاء الموافقة على سياسة الخصوصية');
      return;
    }
    context.read<AuthCubit>().completeProfile(_name.text, _address.text);
  }

  @override
  Widget build(BuildContext context) {
    final cubit = context.watch<AuthCubit>();
    final busy = cubit.isBusy;
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) cubit.restart();
      },
      child: AuthFormLayout(
        onBack: cubit.restart,
        backEnabled: !busy,
        children: [
          const Center(child: AppLogo()),
          const SizedBox(height: 56),
          const Text(
            'إنشاء حساب جديد',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 24,
              fontWeight: FontWeight.w700,
              color: AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 8),
          const Text(
            'أدخل اسمك وعنوانك للمتابعة',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 40),
          TextField(
            controller: _name,
            enabled: !busy,
            maxLength: 50,
            textInputAction: TextInputAction.next,
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
            decoration: appInputDecoration(
              'الاسم بالكامل',
            ).copyWith(counterText: ''),
          ),
          const SizedBox(height: 16),
          TextField(
            controller: _address,
            enabled: !busy,
            maxLength: 50,
            minLines: 2,
            maxLines: 4,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => FocusScope.of(context).unfocus(),
            style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
            decoration: appInputDecoration('العنوان').copyWith(counterText: ''),
          ),
          const SizedBox(height: 16),
          Row(
            children: [
              Checkbox(
                value: _consent,
                materialTapTargetSize: MaterialTapTargetSize.padded,
                visualDensity: VisualDensity.standard,
                semanticLabel: 'أوافق على سياسة الخصوصية',
                onChanged: busy
                    ? null
                    : (value) => setState(() => _consent = value ?? false),
              ),
              Expanded(
                child: Wrap(
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    const Text(
                      'أوافق على',
                      style: TextStyle(fontFamily: 'Cairo', fontSize: 13),
                    ),
                    TextButton(
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                      ),
                      onPressed: busy
                          ? null
                          : () => Navigator.of(context).push(
                              MaterialPageRoute(
                                builder: (_) => const WebViewScreen(
                                  url: ApiConfig.privacyPolicyUrl,
                                  title: 'سياسة الخصوصية',
                                ),
                              ),
                            ),
                      child: const Text(
                        'سياسة الخصوصية',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          color: AppColors.primaryDark,
                          fontWeight: FontWeight.w700,
                          decoration: TextDecoration.underline,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          ElevatedButton(
            onPressed: busy ? null : _submit,
            style: ElevatedButton.styleFrom(
              elevation: 0,
              backgroundColor: AppColors.primary,
              foregroundColor: AppColors.primaryDeep,
              padding: const EdgeInsets.symmetric(vertical: 16),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(16),
              ),
            ),
            child: busy
                ? const AppLoadingIndicator(size: 22)
                : const Text(
                    'متابعة',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 16,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
          ),
        ],
      ),
    );
  }
}
