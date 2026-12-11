import 'dart:async';

/// Core port implemented by feature order-history stores so core services
/// (such as [FcmService]) never import feature modules directly.
abstract interface class OrdersChangeNotifier {
  void notifyOrdersChanged();
}

/// Callback ports wired once at the composition root (`configureDependencies`)
/// so `core/` services (`ApiClient`, `FcmService`, `RoleSwitchService`) remain
/// decoupled from feature Cubits, stores, router, and UI widgets.
class SessionLifecycleHooks {
  final void Function()? onResetDriverSession;
  final FutureOr<void> Function()? onClearActiveOrderStore;
  final Future<void> Function()? onRefreshDriverSession;
  final void Function()? onRestoreCustomerSession;
  final void Function()? onResetOrderPressure;
  final void Function(String route)? onNavigate;
  final void Function(String message)? onShowError;
  final Future<bool> Function({
    required String title,
    required String message,
    required String primaryLabel,
    required String secondaryLabel,
  })? onConfirmAction;

  const SessionLifecycleHooks({
    this.onResetDriverSession,
    this.onClearActiveOrderStore,
    this.onRefreshDriverSession,
    this.onRestoreCustomerSession,
    this.onResetOrderPressure,
    this.onNavigate,
    this.onShowError,
    this.onConfirmAction,
  });
}
