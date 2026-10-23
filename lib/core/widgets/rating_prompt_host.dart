import 'dart:async';

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../di/injection.dart';
import '../services/app_rating_service.dart';
import '../services/storage_service.dart';
import '../../features/customer_history/data/orders_history_store.dart';
import '../../features/customer_history/domain/entities/order_status_mapper.dart';
import '../../features/driver_home/presentation/cubit/driver_session_cubit.dart';
import '../../features/driver_home/presentation/cubit/driver_session_state.dart';
import 'app_rating_dialog.dart';

/// Watches navigation and completed orders, then shows the rating prompt at
/// most once per app session on the customer/captain home screens.
class RatingPromptHost extends StatefulWidget {
  const RatingPromptHost({
    super.key,
    required this.router,
    required this.child,
    this.promptDelay = const Duration(seconds: 3),
  });

  final GoRouter router;
  final Widget child;
  final Duration promptDelay;

  @override
  State<RatingPromptHost> createState() => _RatingPromptHostState();
}

class _RatingPromptHostState extends State<RatingPromptHost>
    with WidgetsBindingObserver {
  Timer? _timer;
  StreamSubscription<void>? _historySubscription;
  StreamSubscription<void>? _observedSubscription;
  DriverSessionCubit? _driverCubit;
  StreamSubscription<DriverSessionState>? _driverSubscription;
  bool _dialogOpen = false;
  bool _promptedThisSession = false;

  AppRatingService get _rating => getIt<AppRatingService>();
  StorageService get _storage => getIt<StorageService>();

  String get _path =>
      widget.router.routerDelegate.currentConfiguration.uri.path;

  bool get _onEligibleRoute {
    final role = _storage.getUserRole();
    return (role == 'customer' && _path == '/customer/home') ||
        (role == 'driver' && _path == '/driver/home');
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    widget.router.routerDelegate.addListener(_scheduleCheck);
    _storage.addListener(_scheduleCheck);
    final history = getIt<OrdersHistoryStore>();
    _historySubscription = history.onOrderCreated.listen(
      (_) => _scheduleCheck(),
    );
    _observedSubscription = history.onOrdersObserved.listen(
      (_) => _scheduleCheck(),
    );
    _scheduleCheck();
  }

  @override
  void didUpdateWidget(covariant RatingPromptHost oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (!identical(oldWidget.router, widget.router)) {
      oldWidget.router.routerDelegate.removeListener(_scheduleCheck);
      widget.router.routerDelegate.addListener(_scheduleCheck);
    }
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _scheduleCheck();
  }

  void _scheduleCheck() {
    _timer?.cancel();
    if (!mounted || _promptedThisSession || _dialogOpen || !_onEligibleRoute) {
      return;
    }
    _timer = Timer(widget.promptDelay, () {
      if (mounted) unawaited(_evaluate());
    });
  }

  Future<void> _evaluate() async {
    if (!mounted || _promptedThisSession || _dialogOpen || !_onEligibleRoute) {
      return;
    }

    final role = _storage.getUserRole();
    var driverHasActiveOrder = false;

    if (role == 'customer') {
      final completedIds = getIt<OrdersHistoryStore>().orders
          .where((order) => order.status == orderStatuses['COMPLETED']!.label)
          .map((order) => int.tryParse(order.orderId))
          .whereType<int>();
      await _rating.recordCompletedOrders(completedIds);
    } else if (role == 'driver') {
      final cubit = getIt<DriverSessionCubit>();
      _attachDriverCubit(cubit);
      final state = cubit.state;
      driverHasActiveOrder = state.activeOrder != null;
      await _rating.recordCompletedOrders(
        state.completedOrders.map((o) => o.id),
      );
    }

    if (!mounted ||
        _promptedThisSession ||
        _dialogOpen ||
        driverHasActiveOrder ||
        !_rating.canPrompt ||
        !_onEligibleRoute) {
      return;
    }

    // This host lives in MaterialApp.builder, above the navigator, so its
    // own context has no Navigator ancestor. Show the dialog through the
    // router's root navigator instead.
    final navigatorContext =
        widget.router.routerDelegate.navigatorKey.currentContext;
    if (navigatorContext == null || !navigatorContext.mounted) return;

    _promptedThisSession = true;
    _dialogOpen = true;
    try {
      await showAppRatingDialog(
        navigatorContext,
        isCustomer: role == 'customer',
      );
    } finally {
      if (mounted) setState(() => _dialogOpen = false);
    }
  }

  void _attachDriverCubit(DriverSessionCubit cubit) {
    if (identical(_driverCubit, cubit) && _driverSubscription != null) return;
    _driverSubscription?.cancel();
    _driverCubit = cubit;
    _driverSubscription = cubit.stream.listen((_) => _scheduleCheck());
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer?.cancel();
    _historySubscription?.cancel();
    _observedSubscription?.cancel();
    _driverSubscription?.cancel();
    widget.router.routerDelegate.removeListener(_scheduleCheck);
    _storage.removeListener(_scheduleCheck);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => widget.child;
}
