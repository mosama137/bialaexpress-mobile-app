import 'package:flutter/material.dart';

/// Blocks walkthroughs without pausing the underlying route or its animations.
class AppTourBlocker extends InheritedWidget {
  const AppTourBlocker({
    super.key,
    required this.blocking,
    required super.child,
  });

  final bool blocking;

  static bool isBlocking(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<AppTourBlocker>()?.blocking ??
      false;

  @override
  bool updateShouldNotify(AppTourBlocker oldWidget) =>
      blocking != oldWidget.blocking;
}

/// A screen owns its replay action; headers only observe its availability.
class AppTourController extends ChangeNotifier {
  VoidCallback? onReplay;
  VoidCallback? onCancel;

  void update({required VoidCallback? replay, required VoidCallback cancel}) {
    onCancel = cancel;
    if (onReplay == replay) return;
    onReplay = replay;
    notifyListeners();
  }
}

/// Connects retained customer tabs to their shared app bar by tour identity.
class AppTourRegistry extends ChangeNotifier {
  final _controllers = <String, AppTourController>{};
  bool _disposed = false;

  AppTourController? operator [](String tourId) => _controllers[tourId];

  void register(String tourId, AppTourController controller) {
    if (_disposed || identical(_controllers[tourId], controller)) return;
    _controllers[tourId] = controller;
    notifyListeners();
  }

  void unregister(String tourId, AppTourController controller) {
    if (_disposed || !identical(_controllers[tourId], controller)) return;
    _controllers.remove(tourId);
    // A tab may be disposed while its parent is rebuilding.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_disposed) notifyListeners();
    });
  }

  void cancelAll() {
    for (final controller in _controllers.values) {
      controller.onCancel?.call();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _controllers.clear();
    super.dispose();
  }
}

class AppTourScope extends InheritedWidget {
  final AppTourRegistry registry;
  final bool Function() isCurrent;

  const AppTourScope({
    super.key,
    required this.registry,
    required this.isCurrent,
    required super.child,
  });

  static AppTourScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<AppTourScope>();

  @override
  bool updateShouldNotify(AppTourScope oldWidget) =>
      registry != oldWidget.registry;
}
