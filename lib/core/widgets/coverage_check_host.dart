import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../network/maintenance_notifier.dart';
import '../network/update_required_notifier.dart';
import '../services/coverage_controller.dart';
import '../theme/app_colors.dart';
import '../tour/app_tour_controller.dart';
import 'app_snackbar.dart';
import 'coverage_check_screen.dart';

/// A pop veto on the underlying root route also disables predictive back.
/// A dispatcher alone cannot stop Android from popping that route directly.
class CoverageNavigationObserver extends NavigatorObserver {
  final _entry = _CoveragePopEntry();
  ModalRoute<dynamic>? _route;

  void setBlocking(bool blocking) => _entry.canPopNotifier.value = !blocking;

  @override
  void didChangeTop(Route<dynamic> topRoute, Route<dynamic>? previousTopRoute) {
    _route?.unregisterPopEntry(_entry);
    _route = topRoute is ModalRoute<dynamic> ? topRoute : null;
    _route?.registerPopEntry(_entry);
  }
}

class _CoveragePopEntry extends PopEntry<Object?> {
  @override
  final ValueNotifier<bool> canPopNotifier = ValueNotifier(true);
}

/// Keeps the router/forms mounted; a coverage result is not a navigation gate.
class CoverageCheckHost extends StatefulWidget {
  const CoverageCheckHost({
    super.key,
    required this.controller,
    required this.router,
    required this.navigationObserver,
    required this.child,
  });

  final CoverageController controller;
  final GoRouter router;
  final CoverageNavigationObserver navigationObserver;
  final Widget child;

  @override
  State<CoverageCheckHost> createState() => _CoverageCheckHostState();
}

class _CoverageCheckHostState extends State<CoverageCheckHost> {
  late final ChildBackButtonDispatcher _backDispatcher;
  Timer? _minimumCheckTimer;
  CoverageStatus _lastStatus = CoverageStatus.idle;
  CoverageStatus? _dismissedStatus;
  bool _requested = false;
  bool _scheduled = false;
  bool _routerCanPop = false;
  bool _updateDialogOpen = false;
  bool _dailyTriggered = false;

  bool get _eligible {
    final path = widget.router.routerDelegate.currentConfiguration.uri.path;
    return widget.controller.isCustomer &&
        !updateRequiredNotifier.value &&
        !maintenanceNotifier.isDown &&
        (path.startsWith('/customer') || path == '/notifications');
  }

  bool get _visible => _eligible && _requested;

  CoverageStatus get _presentedStatus => _minimumCheckTimer?.isActive == true
      ? CoverageStatus.checking
      : widget.controller.status;

  @override
  void initState() {
    super.initState();
    _backDispatcher =
        widget.router.backButtonDispatcher.createChildBackButtonDispatcher()
          ..addCallback(_onBack);
    widget.controller.addListener(_coverageChanged);
    widget.router.routerDelegate.addListener(_routeChanged);
    maintenanceNotifier.addListener(_routeChanged);
    updateRequiredNotifier.addListener(_routeChanged);
    widget.controller.setChecksEnabled(_eligible);
    final lifecycle = WidgetsBinding.instance.lifecycleState;
    widget.controller.start(
      foreground:
          lifecycle != AppLifecycleState.paused &&
          lifecycle != AppLifecycleState.hidden &&
          lifecycle != AppLifecycleState.detached,
    );
    _maybeTriggerDailyCheck();
    _coverageChanged();
  }

  void _maybeTriggerDailyCheck() {
    if (_dailyTriggered || !_eligible) return;
    if (!widget.controller.hasDailyCoverageToday &&
        widget.controller.status == CoverageStatus.idle) {
      _dailyTriggered = true;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted || !_eligible) return;
        unawaited(widget.controller.checkDailyIfNeeded());
      });
    }
  }

  void _routeChanged() {
    if (!_eligible) _minimumCheckTimer?.cancel();
    widget.controller.setChecksEnabled(_eligible);
    _maybeTriggerDailyCheck();
    _scheduleRefresh();
  }

  void _coverageChanged() {
    final controller = widget.controller;
    if (!controller.isCustomer) _dailyTriggered = false;
    if (!_eligible) controller.setChecksEnabled(false);
    if (_eligible &&
        controller.promptingLocationUpdate &&
        !_updateDialogOpen) {
      _showLocationUpdateDialog();
    }
    final status = controller.status;
    if (status == CoverageStatus.checking) _dismissedStatus = null;
    if (status == _dismissedStatus) {
      _lastStatus = status;
      _scheduleRefresh();
      return;
    }
    if (_dismissedStatus != null) _dismissedStatus = null;
    final orderSuccess = controller.consumeOrderSuccess();
    if (_eligible &&
        status == CoverageStatus.checking &&
        _lastStatus != CoverageStatus.checking) {
      _minimumCheckTimer?.cancel();
      // Only hold the presentation; location checks and submission stay immediate.
      _minimumCheckTimer = Timer(
        const Duration(milliseconds: 1500),
        _coverageChanged,
      );
    }
    _lastStatus = status;
    if (!_eligible) _minimumCheckTimer?.cancel();
    if (!controller.isCustomer ||
        controller.promptingLocationUpdate ||
        status == CoverageStatus.idle ||
        (status == CoverageStatus.disabled && !controller.orderFlowActive) ||
        (status == CoverageStatus.available && orderSuccess && !controller.orderFlowActive) ||
        status == CoverageStatus.sessionEnded) {
      _minimumCheckTimer?.cancel();
      _requested = false;
    } else {
      _requested = true;
    }
    _scheduleRefresh();
  }

  void _showLocationUpdateDialog() {
    _updateDialogOpen = true;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) {
        _updateDialogOpen = false;
        return;
      }
      final navContext =
          widget.router.routerDelegate.navigatorKey.currentContext ?? context;
      bool? shouldUpdate;
      try {
        shouldUpdate = await showDialog<bool>(
          context: navContext,
          barrierDismissible: true,
          builder: (dialogContext) => Directionality(
            textDirection: TextDirection.rtl,
            child: AlertDialog(
              backgroundColor: AppColors.white,
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(24),
              ),
              title: Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppColors.primaryFaintTint,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.edit_location_alt_rounded,
                      color: AppColors.primaryDark,
                    ),
                  ),
                  const SizedBox(width: 10),
                  const Expanded(
                    child: Text(
                      'تحديث موقعك؟',
                      style: TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 18,
                        fontWeight: FontWeight.w800,
                        color: AppColors.textPrimary,
                      ),
                    ),
                  ),
                ],
              ),
              content: const Text(
                'هل تريد تحديث موقعك قبل إتمام الطلب؟',
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 14,
                  height: 1.6,
                  color: AppColors.textSecondary,
                ),
              ),
              actionsPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
              actions: [
                Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: () => Navigator.of(dialogContext).pop(true),
                        style: OutlinedButton.styleFrom(
                          foregroundColor: AppColors.primaryDark,
                          side: const BorderSide(color: AppColors.primary),
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          textStyle: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: const Text('نعم'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      child: FilledButton(
                        onPressed: () => Navigator.of(dialogContext).pop(false),
                        style: FilledButton.styleFrom(
                          backgroundColor: AppColors.primary,
                          foregroundColor: AppColors.primaryDeep,
                          minimumSize: const Size(0, 46),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                          textStyle: const TextStyle(
                            fontFamily: 'Cairo',
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        child: const Text('لا، كمل الطلب'),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        );
      } finally {
        _updateDialogOpen = false;
      }
      if (!mounted) return;
      if (shouldUpdate == null) {
        widget.controller.cancelOrder();
      } else {
        widget.controller.resolveLocationUpdatePrompt(shouldUpdate);
      }
    });
  }

  void _scheduleRefresh() {
    widget.navigationObserver.setBlocking(_visible);
    if (_scheduled || !mounted) return;
    _scheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _scheduled = false;
      if (!mounted) return;
      if (_visible) {
        FocusManager.instance.primaryFocus?.unfocus();
        _backDispatcher.takePriority();
      } else {
        widget.router.backButtonDispatcher.forget(_backDispatcher);
      }
      NavigationNotification(
        canHandlePop: _visible || _routerCanPop,
      ).dispatch(context);
      setState(() {});
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<bool> _onBack() async {
    if (!_visible) return false;
    if (_presentedStatus != CoverageStatus.checking) _cancelAndDismiss();
    return true;
  }

  void _continue() {
    widget.controller.confirmOrderSubmission();
    _dismiss();
  }

  void _cancelAndDismiss() {
    widget.controller.cancelOrder();
    _dismiss();
  }

  void _dismiss() {
    _dismissedStatus = widget.controller.status;
    _minimumCheckTimer?.cancel();
    _requested = false;
    _scheduleRefresh();
  }

  @override
  void dispose() {
    _minimumCheckTimer?.cancel();
    widget.navigationObserver.setBlocking(false);
    widget.controller.removeListener(_coverageChanged);
    widget.router.routerDelegate.removeListener(_routeChanged);
    maintenanceNotifier.removeListener(_routeChanged);
    updateRequiredNotifier.removeListener(_routeChanged);
    _backDispatcher.removeCallback(_onBack);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final visible = _visible;
    return Stack(
      fit: StackFit.expand,
      children: [
        ExcludeSemantics(
          excluding: visible,
          child: ExcludeFocus(
            excluding: visible,
            child: AbsorbPointer(
              absorbing: visible,
              child: NotificationListener<NavigationNotification>(
                onNotification: (notification) {
                  _routerCanPop = notification.canHandlePop;
                  if (!visible) return false;
                  const NavigationNotification(
                    canHandlePop: true,
                  ).dispatch(context);
                  return true;
                },
                child: AppTourBlocker(blocking: visible, child: widget.child),
              ),
            ),
          ),
        ),
        if (visible)
          Positioned.fill(
            child: ScaffoldMessenger(
              child: Builder(
                builder: (screenContext) {
                  final loc = widget.controller.currentLocation;
                  return CoverageCheckScreen(
                    status: _presentedStatus,
                    ordering: widget.controller.orderFlowActive,
                    latitude: (loc?['latitude'] as num?)?.toDouble(),
                    longitude: (loc?['longitude'] as num?)?.toDouble(),
                    accuracy: (loc?['accuracy'] as num?)?.toDouble(),
                    onContinue: _continue,
                    onRetry: () async {
                      final handled = await widget.controller.retry();
                      if (!handled && screenContext.mounted && _eligible) {
                        AppSnackbar.error(
                          screenContext,
                          'تعذر فتح الإعدادات. افتح إعدادات الموقع للتطبيق يدوياً ثم أعد التحقق.',
                        );
                      }
                    },
                    onLeave: _cancelAndDismiss,
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}
