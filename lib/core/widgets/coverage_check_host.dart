import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../network/maintenance_notifier.dart';
import '../network/update_required_notifier.dart';
import '../services/coverage_controller.dart';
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
    _coverageChanged();
  }

  void _routeChanged() {
    if (!_eligible) _minimumCheckTimer?.cancel();
    widget.controller.setChecksEnabled(_eligible);
    _scheduleRefresh();
  }

  void _coverageChanged() {
    final controller = widget.controller;
    if (!_eligible) controller.setChecksEnabled(false);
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
        status == CoverageStatus.idle ||
        (status == CoverageStatus.disabled && !controller.orderFlowActive) ||
        (status == CoverageStatus.available &&
            orderSuccess &&
            !controller.orderFlowActive) ||
        status == CoverageStatus.sessionEnded) {
      _minimumCheckTimer?.cancel();
      _requested = false;
    } else {
      _requested = true;
    }
    _scheduleRefresh();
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
    final controller = widget.controller;
    if (controller.orderFlowActive) return;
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
                child: AppTourBlocker(
                  blocking: visible || AppTourBlocker.isBlocking(context),
                  child: widget.child,
                ),
              ),
            ),
          ),
        ),
        if (visible)
          Positioned.fill(
            child: ScaffoldMessenger(
              child: Builder(
                builder: (screenContext) => CoverageCheckScreen(
                  status: _presentedStatus,
                  ordering: widget.controller.orderFlowActive,
                  showLocationGuidance:
                      widget.controller.locationGuidanceVisible,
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
                ),
              ),
            ),
          ),
      ],
    );
  }
}
