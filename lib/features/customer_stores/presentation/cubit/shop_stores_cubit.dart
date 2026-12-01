import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../domain/usecases/get_stores_usecase.dart';
import 'shop_stores_state.dart';

@lazySingleton
class ShopStoresCubit extends Cubit<ShopStoresState> {
  final GetStoresUseCase _getStoresUseCase;
  Future<void>? _inFlight;
  Timer? _retryTimer;

  ShopStoresCubit(this._getStoresUseCase)
      : super(const ShopStoresState.loading());

  /// Loads the store names once per session. A failed load is retried
  /// automatically; concurrent calls share the in-flight request.
  Future<void> load({bool forceRefresh = false}) {
    if (!forceRefresh && state.status == ShopStoresStatus.loaded) {
      return Future.value();
    }
    _retryTimer?.cancel();
    return _inFlight ??= _load().whenComplete(() => _inFlight = null);
  }

  Future<void> _load() async {
    final result = await _getStoresUseCase.call();
    if (isClosed) return;
    switch (result) {
      case Success(data: final stores):
        emit(ShopStoresState.loaded(stores));
      case Failure():
        emit(const ShopStoresState.failed());
        _retryTimer = Timer(const Duration(seconds: 2), () {
          if (!isClosed) load(forceRefresh: true);
        });
    }
  }

  @override
  Future<void> close() {
    _retryTimer?.cancel();
    return super.close();
  }
}
