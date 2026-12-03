import 'package:flutter/material.dart';

import '../di/injection.dart';
import '../models/client_service_area.dart';
import '../network/api_client.dart';
import '../network/api_endpoints.dart';
import '../services/storage_service.dart';
import '../services/user_profile_service.dart';
import '../theme/app_colors.dart';
import '../../features/customer_pricing/presentation/cubit/pricing_cubit.dart';
import 'app_input_decoration.dart';
import 'app_loading_indicator.dart';
import 'app_snackbar.dart';

class ServiceAreaSelectionResult {
  final String serviceAreaId;
  final String? suggestedAreaName;

  const ServiceAreaSelectionResult({
    required this.serviceAreaId,
    this.suggestedAreaName,
  });
}

Future<ClientServiceAreasPayload> fetchClientServiceAreas({
  required bool authenticated,
}) async {
  final endpoint = authenticated
      ? ApiEndpoints.clientServiceAreas
      : ApiEndpoints.publicServiceAreas;
  final res = await getIt<ApiClient>().dio.get(endpoint);
  final data = res.data['data'] as Map<String, dynamic>? ?? const {};
  return ClientServiceAreasPayload.fromJson(data);
}

class ServiceAreaSelectorFields extends StatelessWidget {
  final List<ClientServiceArea> areas;
  final List<String> places;
  final String? selectedAreaId;
  final TextEditingController suggestedController;
  final bool enabled;
  final ValueChanged<String?> onAreaChanged;

  const ServiceAreaSelectorFields({
    super.key,
    required this.areas,
    required this.places,
    required this.selectedAreaId,
    required this.suggestedController,
    required this.onAreaChanged,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    final validSelection =
        selectedAreaId == kOtherServiceAreaId ||
        areas.any((a) => a.id == selectedAreaId);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DropdownButtonFormField<String>(
          key: ValueKey('service-area-dd-$selectedAreaId-${areas.length}'),
          initialValue: validSelection ? selectedAreaId : null,
          isExpanded: true,
          decoration: appInputDecoration('اختر منطقتك'),
          items: [
            for (final area in areas)
              DropdownMenuItem<String>(
                value: area.id,
                child: Text(
                  area.name,
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
                  overflow: TextOverflow.ellipsis,
                ),
              ),
            const DropdownMenuItem<String>(
              value: kOtherServiceAreaId,
              child: Text(
                'منطقتي غير موجودة — اقترح علينا',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: AppColors.primaryDark,
                ),
              ),
            ),
          ],
          onChanged: enabled ? onAreaChanged : null,
        ),
        if (selectedAreaId == kOtherServiceAreaId) ...[
          const SizedBox(height: 12),
          Autocomplete<String>(
            initialValue: TextEditingValue(text: suggestedController.text),
            optionsBuilder: (textEditingValue) {
              if (places.isEmpty) return const Iterable<String>.empty();
              final q = textEditingValue.text.trim();
              if (q.isEmpty) return places;
              return places.where((p) => p.contains(q));
            },
            onSelected: (selection) => suggestedController.text = selection,
            fieldViewBuilder:
                (context, fieldController, focusNode, onFieldSubmitted) {
              return TextField(
                controller: fieldController,
                focusNode: focusNode,
                enabled: enabled,
                maxLength: 100,
                onChanged: (v) => suggestedController.text = v,
                style: const TextStyle(fontFamily: 'Cairo', fontSize: 14),
                decoration: appInputDecoration(
                  'اكتب اسم منطقتك أو اختر من القائمة',
                ).copyWith(counterText: ''),
              );
            },
          ),
          const SizedBox(height: 6),
          const Text(
            'سيتم تسجيل اقتراحك باسمك ورقم هاتفك، وسنعمل على التواجد في منطقتك قريباً.',
            style: TextStyle(
              fontFamily: 'Cairo',
              fontSize: 12,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ],
    );
  }
}

Future<ServiceAreaSelectionResult?> showServiceAreaPickerDialog(
  BuildContext context, {
  String? initialAreaId,
  String? initialSuggestedName,
  bool mandatory = false,
}) async {
  return showDialog<ServiceAreaSelectionResult>(
    context: context,
    barrierDismissible: !mandatory,
    builder: (_) => _ServiceAreaDialog(
      initialAreaId: initialAreaId,
      initialSuggestedName: initialSuggestedName,
      mandatory: mandatory,
    ),
  );
}

class _ServiceAreaDialog extends StatefulWidget {
  final String? initialAreaId;
  final String? initialSuggestedName;
  final bool mandatory;

  const _ServiceAreaDialog({
    this.initialAreaId,
    this.initialSuggestedName,
    this.mandatory = false,
  });

  @override
  State<_ServiceAreaDialog> createState() => _ServiceAreaDialogState();
}

class _ServiceAreaDialogState extends State<_ServiceAreaDialog> {
  ClientServiceAreasPayload? _payload;
  bool _loading = true;
  bool _saving = false;
  String? _error;
  late String? _selectedAreaId = widget.initialAreaId;
  late final TextEditingController _suggestedController = TextEditingController(
    text: widget.initialSuggestedName ?? '',
  );

  @override
  void initState() {
    super.initState();
    _loadAreas();
  }

  @override
  void dispose() {
    _suggestedController.dispose();
    super.dispose();
  }

  Future<void> _loadAreas() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final payload = await fetchClientServiceAreas(authenticated: true);
      if (mounted) setState(() => _payload = payload);
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر تحميل مناطق الخدمة، حاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _save() async {
    final areaId = _selectedAreaId;
    if (areaId == null || areaId.isEmpty) {
      AppSnackbar.error(context, 'يرجى اختيار منطقتك أولاً');
      return;
    }
    final suggested = _suggestedController.text.trim();
    if (areaId == kOtherServiceAreaId && suggested.length < 2) {
      AppSnackbar.error(context, 'يرجى كتابة اسم منطقتك لاقتراحها');
      return;
    }
    if (!widget.mandatory) {
      Navigator.pop(
        context,
        ServiceAreaSelectionResult(
          serviceAreaId: areaId,
          suggestedAreaName: areaId == kOtherServiceAreaId ? suggested : null,
        ),
      );
      return;
    }
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      final ok = await getIt<UserProfileService>().update(
        serviceAreaId: areaId,
        suggestedAreaName: areaId == kOtherServiceAreaId ? suggested : null,
      );
      if (!mounted) return;
      if (!ok) {
        setState(() => _error = 'تعذر حفظ المنطقة، حاول مرة أخرى');
        return;
      }
      await getIt<PricingCubit>().load(force: true);
      if (!mounted) return;
      Navigator.pop(
        context,
        ServiceAreaSelectionResult(
          serviceAreaId: areaId,
          suggestedAreaName: areaId == kOtherServiceAreaId ? suggested : null,
        ),
      );
    } catch (_) {
      if (mounted) setState(() => _error = 'تعذر حفظ المنطقة، تحقق من الاتصال وحاول مرة أخرى');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: !widget.mandatory,
      child: Directionality(
        textDirection: TextDirection.rtl,
        child: AlertDialog(
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
          title: Text(
            widget.mandatory ? 'حدّد منطقتك للمتابعة' : 'تغيير منطقة الخدمة',
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 18,
              fontWeight: FontWeight.bold,
              color: AppColors.textPrimary,
            ),
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  widget.mandatory
                      ? 'يرجى اختيار منطقتك حتى نعرض لك أسعار التوصيل والشحن الخاصة بمنطقتك.'
                      : 'اختر منطقتك الحالية لتحديث أسعار التوصيل والشحن.',
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 16),
                if (_loading)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Center(child: AppLoadingIndicator(size: 28)),
                  )
                else if (_payload == null)
                  Column(
                    children: [
                      Text(
                        _error ?? 'تعذر تحميل المناطق',
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 13,
                          color: Colors.red,
                        ),
                      ),
                      const SizedBox(height: 12),
                      OutlinedButton.icon(
                        onPressed: _loadAreas,
                        icon: const Icon(Icons.refresh),
                        label: const Text('إعادة المحاولة', style: TextStyle(fontFamily: 'Cairo')),
                      ),
                    ],
                  )
                else
                  ServiceAreaSelectorFields(
                    areas: _payload!.areas,
                    places: _payload!.places,
                    selectedAreaId: _selectedAreaId,
                    suggestedController: _suggestedController,
                    enabled: !_saving,
                    onAreaChanged: (v) => setState(() => _selectedAreaId = v),
                  ),
                if (_error != null && _payload != null) ...[
                  const SizedBox(height: 10),
                  Text(
                    _error!,
                    style: const TextStyle(fontFamily: 'Cairo', fontSize: 12, color: Colors.red),
                  ),
                ],
              ],
            ),
          ),
          actions: [
            if (!widget.mandatory)
              TextButton(
                onPressed: _saving ? null : () => Navigator.pop(context),
                child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
              ),
            ElevatedButton(
              onPressed: (_loading || _saving || _payload == null) ? null : _save,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: AppColors.primaryDeep,
              ),
              child: _saving
                  ? const AppLoadingIndicator(size: 18)
                  : const Text(
                      'تأكيد وحفظ',
                      style: TextStyle(fontFamily: 'Cairo', fontWeight: FontWeight.bold),
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

/// Non-dismissible root host that prompts existing customer accounts (role == 'customer')
/// whose `serviceAreaId` is still null after updating the app. Never triggers for captains.
class MandatoryServiceAreaHost extends StatefulWidget {
  final Widget child;

  const MandatoryServiceAreaHost({super.key, required this.child});

  @override
  State<MandatoryServiceAreaHost> createState() => _MandatoryServiceAreaHostState();
}

class _MandatoryServiceAreaHostState extends State<MandatoryServiceAreaHost> {
  final _storage = getIt<StorageService>();
  bool _dialogOpen = false;

  @override
  void initState() {
    super.initState();
    _storage.addListener(_maybePrompt);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybePrompt());
  }

  @override
  void dispose() {
    _storage.removeListener(_maybePrompt);
    super.dispose();
  }

  void _maybePrompt() {
    if (!mounted || _dialogOpen) return;
    if (_storage.isLoggingOut) return;
    if (_storage.getUserRole() != 'customer') return;
    if (!_storage.profileSyncedThisSession) return;
    final areaId = _storage.getServiceAreaId();
    if (areaId != null && areaId.isNotEmpty) return;

    _dialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        _dialogOpen = false;
        return;
      }
      try {
        await showServiceAreaPickerDialog(context, mandatory: true);
      } finally {
        _dialogOpen = false;
        if (mounted) _maybePrompt();
      }
    });
  }

  @override
  Widget build(BuildContext context) => widget.child;
}

class AreaUnavailableBanner extends StatelessWidget {
  final String message;
  final VoidCallback? onChangeArea;

  const AreaUnavailableBanner({
    super.key,
    this.message = kAreaUnavailableMessage,
    this.onChangeArea,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: const Color(0xFFFFF8E1),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: const Color(0xFFFFD54F)),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Icon(Icons.location_off_outlined, color: Color(0xFFE65100), size: 22),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  message,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                if (onChangeArea != null) ...[
                  const SizedBox(height: 6),
                  GestureDetector(
                    onTap: onChangeArea,
                    child: const Text(
                      'تغيير المنطقة',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.bold,
                        color: AppColors.primaryDark,
                        decoration: TextDecoration.underline,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
      ),
    );
  }
}
