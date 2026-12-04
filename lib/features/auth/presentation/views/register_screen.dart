import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/models/client_service_area.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_input_decoration.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/service_area_picker.dart';
import '../../../../core/widgets/shimmer.dart';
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
        });
      }
    } catch (_) {
      if (mounted) {
        setState(
          () => _areasError = 'تعذر تحميل مناطق الخدمة، اضغط لإعادة المحاولة',
        );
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
      suggestedAreaName:
          _selectedAreaId == kOtherServiceAreaId ? suggested : null,
    );
  }

  void _openPrivacyPolicy() {
    Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => const WebViewScreen(
          url: ApiConfig.privacyPolicyUrl,
          title: 'سياسة الخصوصية',
        ),
      ),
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
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(
          backgroundColor: AppColors.surface,
          body: Stack(
            children: [
              // Clean soft top wash — replaces harsh overlapping circles.
              Positioned(
                top: 0,
                left: 0,
                right: 0,
                height: 260,
                child: IgnorePointer(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppColors.primaryFaintTint,
                          AppColors.shopSurface.withValues(alpha: 0.45),
                          AppColors.surface.withValues(alpha: 0),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SafeArea(
                child: Column(
                  children: [
                    _RegisterTopBar(
                      onBack: busy ? null : cubit.restart,
                    ),
                    Expanded(
                      child: SingleChildScrollView(
                        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 480),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                const _RegisterHeader(),
                                const SizedBox(height: 20),
                                _buildFormCard(busy),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildFormCard(bool busy) {
    return Container(
      padding: const EdgeInsets.fromLTRB(18, 20, 18, 20),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: AppColors.primaryDeep.withValues(alpha: 0.06),
            blurRadius: 24,
            offset: const Offset(0, 10),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const _FieldLabel(text: 'الاسم بالكامل'),
          const SizedBox(height: 8),
          TextField(
            controller: _name,
            enabled: !busy,
            maxLength: 50,
            textInputAction: TextInputAction.next,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14.5,
              color: AppColors.textPrimary,
            ),
            decoration: modernInputDecoration(
              'مثال: أحمد محمد',
              prefixIcon: Icons.person_outline_rounded,
            ).copyWith(counterText: ''),
          ),
          const SizedBox(height: 16),
          const _FieldLabel(text: 'منطقة الخدمة'),
          const SizedBox(height: 8),
          if (_loadingAreas)
            const AppShimmer(
              child: ShimmerBox(height: 52, borderRadius: 14),
            )
          else if (_areasPayload == null)
            OutlinedButton.icon(
              onPressed: busy ? null : _loadAreas,
              style: OutlinedButton.styleFrom(
                minimumSize: const Size.fromHeight(50),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                ),
              ),
              icon: const Icon(Icons.refresh_rounded, size: 18),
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
              dropdownIcon: const Icon(
                Icons.keyboard_arrow_down_rounded,
                color: AppColors.primaryDark,
              ),
              dropdownDecoration: modernInputDecoration(
                'اختر منطقتك',
                prefixIcon: Icons.location_on_outlined,
              ),
              suggestedDecoration: modernInputDecoration(
                'اكتب اسم منطقتك أو اختر من القائمة',
                prefixIcon: Icons.edit_location_alt_outlined,
              ),
            ),
          const SizedBox(height: 16),
          const _FieldLabel(text: 'العنوان بالتفصيل'),
          const SizedBox(height: 8),
          TextField(
            controller: _address,
            enabled: !busy,
            maxLength: 50,
            minLines: 2,
            maxLines: 3,
            textInputAction: TextInputAction.done,
            onSubmitted: (_) => FocusScope.of(context).unfocus(),
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 14.5,
              color: AppColors.textPrimary,
            ),
            decoration: modernInputDecoration(
              'الشارع، رقم العمارة، علامة مميزة',
              prefixIcon: Icons.home_outlined,
            ).copyWith(counterText: ''),
          ),
          const SizedBox(height: 12),
          _PrivacyConsentTile(
            value: _consent,
            enabled: !busy,
            onChanged: (value) => setState(() => _consent = value),
            onOpenPolicy: _openPrivacyPolicy,
          ),
          const SizedBox(height: 16),
          Container(
            decoration: BoxDecoration(
              borderRadius: BorderRadius.circular(16),
              boxShadow: (!busy && _consent)
                  ? [
                      BoxShadow(
                        color: AppColors.primary.withValues(alpha: 0.35),
                        blurRadius: 16,
                        offset: const Offset(0, 6),
                      ),
                    ]
                  : null,
            ),
            child: ElevatedButton(
              onPressed: (!busy && _consent) ? _submit : null,
              style: ElevatedButton.styleFrom(
                elevation: 0,
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.primaryDeep,
                disabledBackgroundColor: AppColors.inactive,
                disabledForegroundColor: AppColors.secondary,
                minimumSize: const Size.fromHeight(54),
                padding: const EdgeInsets.symmetric(
                  vertical: 14,
                  horizontal: 20,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(16),
                ),
              ),
              child: busy
                  ? const AppLoadingIndicator(size: 22)
                  : const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          'متابعة',
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        SizedBox(width: 8),
                        Icon(Icons.arrow_forward_rounded, size: 19),
                      ],
                    ),
            ),
          ),
        ],
      ),
    );
  }
}

class _RegisterTopBar extends StatelessWidget {
  const _RegisterTopBar({required this.onBack});

  final VoidCallback? onBack;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Material(
          color: AppColors.white,
          shape: const CircleBorder(),
          elevation: 0,
          child: Ink(
            decoration: BoxDecoration(
              color: AppColors.white,
              shape: BoxShape.circle,
              border: Border.all(color: AppColors.border),
            ),
            child: IconButton(
              icon: const BackButtonIcon(),
              color: AppColors.textPrimary,
              tooltip: MaterialLocalizations.of(context).backButtonTooltip,
              onPressed: onBack,
            ),
          ),
        ),
      ),
    );
  }
}

class _RegisterHeader extends StatelessWidget {
  const _RegisterHeader();

  @override
  Widget build(BuildContext context) {
    return Column(
      children: [
        Container(
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            color: AppColors.white,
            borderRadius: BorderRadius.circular(22),
            boxShadow: [
              BoxShadow(
                color: AppColors.primary.withValues(alpha: 0.24),
                blurRadius: 20,
                offset: const Offset(0, 8),
              ),
            ],
          ),
          child: ClipRRect(
            borderRadius: BorderRadius.circular(18),
            child: Image.asset(
              'assets/images/logo.png',
              width: 68,
              height: 68,
              fit: BoxFit.cover,
            ),
          ),
        ),
        const SizedBox(height: 14),
        const Text(
          'إنشاء حساب جديد',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 22,
            fontWeight: FontWeight.w700,
            color: AppColors.textPrimary,
          ),
        ),
        const SizedBox(height: 4),
        const Text(
          'أكمل بياناتك الأساسية لتصلك طلباتك بأسرع وقت',
          textAlign: TextAlign.center,
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 13.5,
            color: AppColors.textSecondary,
          ),
        ),
      ],
    );
  }
}

class _FieldLabel extends StatelessWidget {
  const _FieldLabel({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    return Text(
      text,
      style: const TextStyle(
        fontFamily: 'Cairo',
        fontSize: 13,
        fontWeight: FontWeight.w700,
        color: AppColors.textPrimary,
      ),
    );
  }
}

class _PrivacyConsentTile extends StatelessWidget {
  const _PrivacyConsentTile({
    required this.value,
    required this.enabled,
    required this.onChanged,
    required this.onOpenPolicy,
  });

  final bool value;
  final bool enabled;
  final ValueChanged<bool> onChanged;
  final VoidCallback onOpenPolicy;

  @override
  Widget build(BuildContext context) {
    return Row(
      children: [
        Checkbox(
          value: value,
          materialTapTargetSize: MaterialTapTargetSize.padded,
          visualDensity: VisualDensity.standard,
          activeColor: AppColors.primaryDark,
          checkColor: AppColors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(6),
          ),
          side: BorderSide(
            color: AppColors.primaryDark.withValues(alpha: 0.45),
            width: 1.5,
          ),
          semanticLabel: 'أوافق على سياسة الخصوصية',
          onChanged: enabled ? (v) => onChanged(v ?? false) : null,
        ),
        Expanded(
          child: Wrap(
            crossAxisAlignment: WrapCrossAlignment.center,
            spacing: 4,
            children: [
              GestureDetector(
                onTap: enabled ? () => onChanged(!value) : null,
                child: const Text(
                  'أوافق على',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              InkWell(
                onTap: enabled ? onOpenPolicy : null,
                borderRadius: BorderRadius.circular(6),
                child: const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                  child: Text(
                    'سياسة الخصوصية',
                    style: TextStyle(
                      fontFamily: 'Cairo',
                      fontSize: 13,
                      color: AppColors.primaryDark,
                      fontWeight: FontWeight.w700,
                      decoration: TextDecoration.underline,
                      decorationColor: AppColors.primaryDark,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}
