import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../di/injection.dart';
import '../network/maintenance_notifier.dart';
import '../network/update_required_notifier.dart';
import '../services/storage_service.dart';
import '../services/whats_new_release.dart';
import '../tour/app_tour_controller.dart';
import 'whats_new_dialog.dart';

/// Displays [WhatsNewDialog] at most once per [WhatsNewRelease.id] on the
/// customer home screen for returning/updated customers, after any mandatory
/// service-area selection completes and without colliding with app tours,
/// maintenance, or force-update gates.
class WhatsNewHost extends StatefulWidget {
  const WhatsNewHost({
    super.key,
    required this.router,
    required this.child,
    this.release = kCurrentWhatsNewRelease,
    this.promptDelay = const Duration(milliseconds: 600),
    this.showDialogBuilder,
  });

  final GoRouter router;
  final Widget child;
  final WhatsNewRelease release;
  final Duration promptDelay;
  final Future<void> Function(BuildContext context, WhatsNewRelease release)?
  showDialogBuilder;

  @override
  State<WhatsNewHost> createState() => _WhatsNewHostState();
}

class _WhatsNewHostState extends State<WhatsNewHost> {
  Timer? _timer;
  bool _dialogOpen = false;

  StorageService? get _storage =>
      getIt.isRegistered<StorageService>() ? getIt<StorageService>() : null;

  String get _path =>
      widget.router.routerDelegate.currentConfiguration.uri.path;

  bool get _isEligible {
    final storage = _storage;
    if (storage == null) return false;
    if (maintenanceNotifier.isDown || updateRequiredNotifier.value) {
      return false;
    }
    if (storage.isLoggingOut || storage.getUserRole() != 'customer') {
      return false;
    }
    if (_path != '/customer/home') return false;
    final areaId = storage.getServiceAreaId()?.trim();
    if (areaId == null || areaId.isEmpty) return false;
    return storage.getSeenWhatsNewReleaseId() != widget.release.id;
  }

  @override
  void initState() {
    super.initState();
    widget.router.routerDelegate.addListener(_scheduleCheck);
    _storage?.addListener(_scheduleCheck);
    maintenanceNotifier.addListener(_scheduleCheck);
    updateRequiredNotifier.addListener(_scheduleCheck);
    // Defer initial _scheduleCheck to didChangeDependencies so reading
    // AppTourBlocker (InheritedWidget) never throws during initState.
  }

  @override
  void didUpdateWidget(covariant WhatsNewHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.router, widget.router)) {
      oldWidget.router.routerDelegate.removeListener(_scheduleCheck);
      widget.router.routerDelegate.addListener(_scheduleCheck);
    }
    _scheduleCheck();
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _scheduleCheck();
  }

  void _scheduleCheck() {
    _timer?.cancel();
    if (!mounted || _dialogOpen || !_isEligible) return;
    if (AppTourBlocker.isBlocking(context)) return;

    _timer = Timer(widget.promptDelay, () {
      if (mounted) unawaited(_maybeShow());
    });
  }

  Future<void> _maybeShow() async {
    if (!mounted || _dialogOpen || !_isEligible) return;
    if (AppTourBlocker.isBlocking(context)) return;

    final navContext =
        widget.router.routerDelegate.navigatorKey.currentContext;
    if (navContext == null || !navContext.mounted) return;

    final storage = _storage;
    if (storage == null) return;

    setState(() => _dialogOpen = true);
    // Persist before awaiting dismissal so killing the app mid-dialog won't
    // re-show the popup on the next launch.
    await storage.markWhatsNewSeen(widget.release.id);

    try {
      if (!navContext.mounted) return;
      final presenter = widget.showDialogBuilder;
      if (presenter != null) {
        await presenter(navContext, widget.release);
      } else {
        await showWhatsNewDialog(navContext, release: widget.release);
      }
    } catch (e, st) {
      if (kDebugMode) {
        debugPrint('WhatsNewHost failed to open dialog: $e\n$st');
      }
    } finally {
      if (mounted) setState(() => _dialogOpen = false);
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    widget.router.routerDelegate.removeListener(_scheduleCheck);
    _storage?.removeListener(_scheduleCheck);
    maintenanceNotifier.removeListener(_scheduleCheck);
    updateRequiredNotifier.removeListener(_scheduleCheck);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final ancestorBlocking = AppTourBlocker.isBlocking(context);
    return AppTourBlocker(
      blocking: _dialogOpen || ancestorBlocking,
      child: widget.child,
    );
  }
}
