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
  Timer? _successTimer;
  Timer? _minimumCheckTimer;
  CoverageStatus _lastStatus = CoverageStatus.idle;
  bool _requested = false;
  bool _ordering = false;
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
    widget.controller.setAutomaticChecksEnabled(_eligible);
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
    widget.controller.setAutomaticChecksEnabled(_eligible);
    _scheduleRefresh();
  }

  void _coverageChanged() {
    _successTimer?.cancel();
    final controller = widget.controller;
    if (!_eligible) controller.setAutomaticChecksEnabled(false);
    final status = controller.status;
    if (_eligible &&
        status == CoverageStatus.checking &&
        _lastStatus != CoverageStatus.checking) {
      _minimumCheckTimer?.cancel();
      // Only hold the presentation; location checks and submission stay immediate.
      _minimumCheckTimer =
          Timer(const Duration(milliseconds: 1500), _coverageChanged);
    }
    _lastStatus = status;
    if (!_eligible) _minimumCheckTimer?.cancel();
    if (!controller.isCustomer ||
        status == CoverageStatus.idle ||
        status == CoverageStatus.disabled ||
        status == CoverageStatus.sessionEnded) {
      _minimumCheckTimer?.cancel();
      _requested = false;
      _ordering = false;
    } else {
      if (status == CoverageStatus.checking) {
        _ordering = controller.checkingOrder || (_requested && _ordering);
      }
      _requested = true;
      // The original submit continues itself. Retry/settings checks never replay
      // an order, and their success screen waits for the user to return instead.
      if (_presentedStatus == CoverageStatus.available &&
          controller.checkingOrder) {
        _successTimer = Timer(const Duration(milliseconds: 900), _dismiss);
      }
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
    if (_presentedStatus != CoverageStatus.checking) _dismiss();
    return true;
  }

  void _dismiss() {
    _successTimer?.cancel();
    _minimumCheckTimer?.cancel();
    _requested = false;
    _ordering = false;
    _scheduleRefresh();
  }

  @override
  void dispose() {
    _successTimer?.cancel();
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
                builder: (screenContext) => CoverageCheckScreen(
                  status: _presentedStatus,
                  ordering: _ordering,
                  onContinue: _dismiss,
                  onRetry: () async {
                    final handled = await widget.controller.retry();
                    if (!handled && screenContext.mounted && _eligible) {
                      AppSnackbar.error(
                        screenContext,
                        'تعذر فتح الإعدادات. افتح إعدادات الموقع للتطبيق يدوياً ثم أعد التحقق.',
                      );
                    }
                  },
                ),
              ),
            ),
          ),
      ],
    );
  }
}
