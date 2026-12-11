import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:go_router/go_router.dart';

import '../di/injection.dart';
import '../models/client_service_area.dart';
import '../network/api_client.dart';
import '../network/api_endpoints.dart';
import '../network/maintenance_notifier.dart';
import '../network/update_required_notifier.dart';
import '../services/storage_service.dart';
import '../services/user_profile_service.dart';
import '../theme/app_colors.dart';
import '../tour/app_tour_controller.dart';
import '../../features/customer_pricing/presentation/cubit/pricing_cubit.dart';
import 'app_input_decoration.dart';
import 'app_loading_indicator.dart';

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
  final InputDecoration? dropdownDecoration;
  final InputDecoration? suggestedDecoration;
  final Widget? dropdownIcon;

  const ServiceAreaSelectorFields({
    super.key,
    required this.areas,
    required this.places,
    required this.selectedAreaId,
    required this.suggestedController,
    required this.onAreaChanged,
    this.enabled = true,
    this.dropdownDecoration,
    this.suggestedDecoration,
    this.dropdownIcon,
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
          icon: dropdownIcon,
          dropdownColor: AppColors.white,
          borderRadius: BorderRadius.circular(14),
          decoration: dropdownDecoration ?? appInputDecoration('اختر منطقتك'),
          items: [
            for (final area in areas)
              DropdownMenuItem<String>(
                value: area.id,
                child: Text(
                  area.name,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    color: AppColors.textPrimary,
                  ),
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
                decoration:
                    (suggestedDecoration ??
                            appInputDecoration(
                              'اكتب اسم منطقتك أو اختر من القائمة',
                            ))
                        .copyWith(counterText: ''),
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
      setState(() => _error = 'يرجى اختيار منطقتك أولاً');
      return;
    }
    final suggested = _suggestedController.text.trim();
    if (areaId == kOtherServiceAreaId && suggested.length < 2) {
      setState(() => _error = 'يرجى كتابة اسم منطقتك لاقتراحها');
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
      if (getIt.isRegistered<PricingCubit>()) {
        await getIt<PricingCubit>().load(force: true);
      }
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
                    onAreaChanged: (v) => setState(() {
                      _selectedAreaId = v;
                      _error = null;
                    }),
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
///
/// Lives in `MaterialApp.router(builder: ...)`, above the root [Navigator], so dialogs
/// must be shown through [router]'s root navigator context. Also blocks screen walkthrough
/// tours via [AppTourBlocker] while area selection is pending/open so the tour never
/// collides with the mandatory popup.
class MandatoryServiceAreaHost extends StatefulWidget {
  final GoRouter router;
  final Widget child;
  final Future<ServiceAreaSelectionResult?> Function(BuildContext context)?
      showDialogBuilder;
  final Future<bool> Function()? refreshProfile;
  final Duration retryDelay;

  const MandatoryServiceAreaHost({
    super.key,
    required this.router,
    required this.child,
    @visibleForTesting this.showDialogBuilder,
    @visibleForTesting this.refreshProfile,
    @visibleForTesting this.retryDelay = const Duration(seconds: 4),
  });

  @override
  State<MandatoryServiceAreaHost> createState() => _MandatoryServiceAreaHostState();
}

class _MandatoryServiceAreaHostState extends State<MandatoryServiceAreaHost> {
  final _storage = getIt<StorageService>();
  bool _dialogOpen = false;
  bool _promptScheduled = false;
  bool _rebuildScheduled = false;
  bool _blockingTour = false;
  bool _refreshInFlight = false;
  int _retryAttempt = 0;
  Timer? _retryTimer;

  String get _path =>
      widget.router.routerDelegate.currentConfiguration.uri.path;

  bool get _onEligibleRoute =>
      !maintenanceNotifier.isDown &&
      !updateRequiredNotifier.value &&
      (_path.startsWith('/customer') || _path == '/notifications');

  bool get _needsAreaSelection {
    if (_storage.isLoggingOut) return false;
    if (_storage.getUserRole() != 'customer') return false;
    final areaId = _storage.getServiceAreaId();
    return areaId == null || areaId.isEmpty;
  }

  bool get _shouldBlockTour =>
      _dialogOpen || (_onEligibleRoute && _needsAreaSelection);

  @override
  void initState() {
    super.initState();
    _blockingTour = _shouldBlockTour;
    _storage.addListener(_onStateChanged);
    widget.router.routerDelegate.addListener(_onStateChanged);
    maintenanceNotifier.addListener(_onStateChanged);
    updateRequiredNotifier.addListener(_onStateChanged);
    WidgetsBinding.instance.addPostFrameCallback((_) => _maybePrompt());
  }

  @override
  void didUpdateWidget(covariant MandatoryServiceAreaHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.router, widget.router)) {
      oldWidget.router.routerDelegate.removeListener(_onStateChanged);
      widget.router.routerDelegate.addListener(_onStateChanged);
      _onStateChanged();
    }
  }

  @override
  void dispose() {
    _cancelRetryTimer();
    _storage.removeListener(_onStateChanged);
    widget.router.routerDelegate.removeListener(_onStateChanged);
    maintenanceNotifier.removeListener(_onStateChanged);
    updateRequiredNotifier.removeListener(_onStateChanged);
    super.dispose();
  }

  void _cancelRetryTimer() {
    _retryTimer?.cancel();
    _retryTimer = null;
    _retryAttempt = 0;
  }

  void _syncTourBlocking() {
    final nextBlocking = _shouldBlockTour;
    if (nextBlocking == _blockingTour) return;
    _blockingTour = nextBlocking;
    if (!mounted) return;
    if (SchedulerBinding.instance.schedulerPhase ==
        SchedulerPhase.persistentCallbacks) {
      if (_rebuildScheduled) return;
      _rebuildScheduled = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        _rebuildScheduled = false;
        if (mounted) setState(() {});
      });
      WidgetsBinding.instance.ensureVisualUpdate();
    } else {
      setState(() {});
    }
  }

  void _onStateChanged() {
    if (!mounted) return;
    _syncTourBlocking();
    _maybePrompt();
  }

  void _ensureProfileSyncRetry() {
    if (!mounted || _refreshInFlight || _retryTimer != null) return;
    if (!_onEligibleRoute || !_needsAreaSelection) return;
    if (_storage.profileSyncedThisSession) return;

    final multiplier = 1 << _retryAttempt.clamp(0, 2); // 1x, 2x, 4x
    final baseMs = widget.retryDelay.inMilliseconds;
    final cappedMs = (baseMs * multiplier).clamp(baseMs, 15000);
    _retryTimer = Timer(Duration(milliseconds: cappedMs), () {
      _retryTimer = null;
      unawaited(_runProfileRefresh());
    });
  }

  Future<void> _runProfileRefresh() async {
    if (!mounted || _refreshInFlight) return;
    if (!_onEligibleRoute || !_needsAreaSelection) return;
    if (_storage.profileSyncedThisSession) return;

    _refreshInFlight = true;
    bool synced = false;
    try {
      final refresher = widget.refreshProfile;
      if (refresher != null) {
        synced = await refresher();
      } else if (getIt.isRegistered<UserProfileService>()) {
        synced = await getIt<UserProfileService>().refresh();
      }
    } catch (_) {
      synced = false;
    } finally {
      _refreshInFlight = false;
    }

    if (!mounted) return;
    if (synced || _storage.profileSyncedThisSession) {
      _cancelRetryTimer();
      _onStateChanged();
    } else if (_onEligibleRoute && _needsAreaSelection) {
      _retryAttempt = (_retryAttempt + 1).clamp(0, 3);
      _ensureProfileSyncRetry();
    }
  }

  void _maybePrompt() {
    if (!mounted || _dialogOpen || _promptScheduled) return;
    if (!_onEligibleRoute || !_needsAreaSelection) {
      _cancelRetryTimer();
      return;
    }
    if (!_storage.profileSyncedThisSession) {
      _ensureProfileSyncRetry();
      return;
    }
    _cancelRetryTimer();

    final navigatorContext =
        widget.router.routerDelegate.navigatorKey.currentContext;
    if (navigatorContext == null || !navigatorContext.mounted) return;

    _promptScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      _promptScheduled = false;
      if (!mounted || _dialogOpen) return;
      if (!_onEligibleRoute || !_needsAreaSelection) return;
      if (!_storage.profileSyncedThisSession) return;

      // This host lives in MaterialApp.builder, above the navigator, so its
      // own context has no Navigator ancestor. Show the dialog through the
      // router's root navigator instead.
      final navContext =
          widget.router.routerDelegate.navigatorKey.currentContext;
      if (navContext == null || !navContext.mounted) return;

      _dialogOpen = true;
      _syncTourBlocking();
      var completedWithoutError = false;
      try {
        final presenter = widget.showDialogBuilder;
        if (presenter != null) {
          await presenter(navContext);
        } else {
          await showServiceAreaPickerDialog(navContext, mandatory: true);
        }
        completedWithoutError = true;
      } catch (e, st) {
        if (kDebugMode) {
          debugPrint('MandatoryServiceAreaHost failed to open dialog: $e\n$st');
        }
      } finally {
        _dialogOpen = false;
        if (mounted) _syncTourBlocking();
      }
      if (completedWithoutError &&
          mounted &&
          _onEligibleRoute &&
          _needsAreaSelection) {
        _maybePrompt();
      }
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  @override
  Widget build(BuildContext context) {
    final ancestorBlocking = AppTourBlocker.isBlocking(context);
    return AppTourBlocker(
      blocking: _blockingTour || ancestorBlocking,
      child: widget.child,
    );
  }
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
