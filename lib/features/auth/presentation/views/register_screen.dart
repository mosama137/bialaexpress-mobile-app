import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/models/client_service_area.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_input_decoration.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_logo.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/auth_form_layout.dart';
import '../../../../core/widgets/service_area_picker.dart';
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
  final _suggestedArea = TextEditingController();
  bool _consent = false;
  ClientServiceAreasPayload? _areasPayload;
  bool _loadingAreas = true;
  String? _areasError;
  String? _selectedAreaId;

  @override
  void initState() {
    super.initState();
    _loadAreas();
  }

  Future<void> _loadAreas() async {
    setState(() {
      _loadingAreas = true;
      _areasError = null;
    });
    try {
      final payload = await fetchClientServiceAreas(authenticated: false);
      if (mounted) {
        setState(() {
          _areasPayload = payload;
          if (_selectedAreaId == null && payload.areas.length == 1) {
            _selectedAreaId = payload.areas.first.id;
          }
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _areasError = 'تعذر تحميل مناطق الخدمة، اضغط لإعادة المحاولة');
      }
    } finally {
      if (mounted) setState(() => _loadingAreas = false);
    }
  }

  @override
  void dispose() {
    _name.dispose();
    _address.dispose();
    _suggestedArea.dispose();
    super.dispose();
  }

  void _submit() {
    if (!_consent) {
      AppSnackbar.error(context, 'برجاء الموافقة على سياسة الخصوصية');
      return;
    }
    if (_selectedAreaId == null || _selectedAreaId!.isEmpty) {
      AppSnackbar.error(context, 'يرجى اختيار منطقتك أولاً');
      return;
    }
    final suggested = _suggestedArea.text.trim();
    if (_selectedAreaId == kOtherServiceAreaId && suggested.length < 2) {
      AppSnackbar.error(context, 'يرجى كتابة اسم منطقتك لاقتراحها');
      return;
    }
    context.read<AuthCubit>().completeProfile(
      _name.text,
      _address.text,
      serviceAreaId: _selectedAreaId,
      suggestedAreaName: _selectedAreaId == kOtherServiceAreaId ? suggested : null,
    );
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
          const SizedBox(height: 36),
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
            'أدخل اسمك ومنطقتك وعنوانك للمتابعة',
            textAlign: TextAlign.center,
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14,
              color: AppColors.textSecondary,
            ),
          ),
          const SizedBox(height: 28),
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
          if (_loadingAreas)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(child: AppLoadingIndicator(size: 24)),
            )
          else if (_areasPayload == null)
            OutlinedButton.icon(
              onPressed: busy ? null : _loadAreas,
              icon: const Icon(Icons.refresh),
              label: Text(
                _areasError ?? 'إعادة تحميل مناطق الخدمة',
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 13),
              ),
            )
          else
            ServiceAreaSelectorFields(
              areas: _areasPayload!.areas,
              places: _areasPayload!.places,
              selectedAreaId: _selectedAreaId,
              suggestedController: _suggestedArea,
              enabled: !busy,
              onAreaChanged: (v) => setState(() => _selectedAreaId = v),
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
