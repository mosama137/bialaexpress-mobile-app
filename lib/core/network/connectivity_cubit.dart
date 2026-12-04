import 'dart:async';
import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

sealed class ConnectivityState extends Equatable {
  const ConnectivityState();

  @override
  List<Object?> get props => [];
}

class ConnectivityOnline extends ConnectivityState {
  const ConnectivityOnline();
}

class ConnectivityOffline extends ConnectivityState {
  const ConnectivityOffline();
}

/// Device-level connectivity only (WiFi/cellular/none) — not a real
/// reachability check against the backend. A WiFi network with no real
/// internet (captive portal) will read as online until a request fails.
@lazySingleton
class ConnectivityCubit extends Cubit<ConnectivityState> {
  late final StreamSubscription<List<ConnectivityResult>> _subscription;

  /// [initial]/[stream] are injectable seams for tests — production code
  /// always uses the real `Connectivity()` plugin instance.
  ///
  /// When [initial] is omitted (production), we start optimistically online
  /// until `checkConnectivity()` resolves so the offline banner does not flash
  /// red on cold start or prematurely gate startup requests.
  ConnectivityCubit({
    @ignoreParam ConnectivityResult? initial,
    @ignoreParam Stream<List<ConnectivityResult>>? stream,
  }) : super(
         initial != null ? _stateFor(initial) : const ConnectivityOnline(),
       ) {
    _subscription = (stream ?? Connectivity().onConnectivityChanged).listen(
      (results) {
        if (!isClosed) emit(_stateForResults(results));
      },
    );
    if (initial == null) {
      Connectivity().checkConnectivity().then((results) {
        if (!isClosed) emit(_stateForResults(results));
      }).catchError((_) {});
    }
  }

  bool get isOffline => state is ConnectivityOffline;

  static ConnectivityState _stateFor(ConnectivityResult result) =>
      result == ConnectivityResult.none ? const ConnectivityOffline() : const ConnectivityOnline();

  static ConnectivityState _stateForResults(List<ConnectivityResult> results) =>
      results.isEmpty || results.every((r) => r == ConnectivityResult.none)
          ? const ConnectivityOffline()
          : const ConnectivityOnline();

  @override
  Future<void> close() {
    _subscription.cancel();
    return super.close();
  }
}
