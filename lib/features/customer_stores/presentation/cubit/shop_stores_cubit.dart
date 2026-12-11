import 'dart:async';
import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/network/result.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/utils/retry_scheduler.dart';
import '../../data/models/shop_store_model.dart';
import '../../domain/entities/shop_store.dart';
import '../../domain/usecases/get_stores_usecase.dart';
import 'shop_stores_state.dart';

@lazySingleton
class ShopStoresCubit extends Cubit<ShopStoresState> {
  final GetStoresUseCase _getStoresUseCase;
  final StorageService? _storage;
  final RetryScheduler _retryScheduler;
  Future<void>? _inFlight;
  bool _syncedFromNetwork = false;

  ShopStoresCubit(
    this._getStoresUseCase, [
    @ignoreParam StorageService? storage,
  ]) : _storage = storage ??
            (getIt.isRegistered<StorageService>() ? getIt<StorageService>() : null),
       _retryScheduler = RetryScheduler(),
       super(_initialStateFromCache(
         storage ??
             (getIt.isRegistered<StorageService>()
                 ? getIt<StorageService>()
                 : null),
       )) {
    addSessionInvalidationListener(_storage, reset);
  }

  static ShopStoresState _initialStateFromCache(StorageService? storage) {
    final raw = storage?.getShopStoresJson();
    if (raw == null || raw.isEmpty) return const ShopStoresState.loading();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const ShopStoresState.loading();
      final stores = decoded
          .whereType<Map<String, dynamic>>()
          .map((e) {
            final model = ShopStoreModel.fromJson(e);
            return ShopStore(
              id: model.id,
              category: model.category,
              name: model.name,
              whatsappNumber: model.whatsappNumber,
              isOpen: model.isOpen,
              imgUrl: model.imgUrl,
              openTime: model.openTime,
              closeTime: model.closeTime,
            );
          })
          .toList();
      if (stores.isEmpty) return const ShopStoresState.loading();
      return ShopStoresState.loaded(stores);
    } catch (_) {
      return const ShopStoresState.loading();
    }
  }

  Future<void> _persistCache(List<ShopStore> stores) async {
    final storage = _storage;
    if (storage == null) return;
    try {
      final payload = stores
          .map(
            (s) => {
              'id': s.id,
              'category': s.category,
              'name': s.name,
              'whatsappNumber': s.whatsappNumber,
              'isOpen': s.isOpen,
              'imgUrl': s.imgUrl,
              'openTime': s.openTime,
              'closeTime': s.closeTime,
            },
          )
          .toList();
      await storage.saveShopStoresJson(jsonEncode(payload));
    } catch (_) {
      // Non-critical cache write failure.
    }
  }

  void reset() {
    _retryScheduler.reset();
    _inFlight = null;
    _syncedFromNetwork = false;
    if (!isClosed) emit(const ShopStoresState.loading());
  }

  /// Loads the store names once per session (or refreshes cached stores in the
  /// background). A failed load is retried with bounded exponential backoff;
  /// concurrent calls share the in-flight request.
  Future<void> load({bool forceRefresh = false}) {
    if (!forceRefresh &&
        _syncedFromNetwork &&
        state.status == ShopStoresStatus.loaded) {
      return Future.value();
    }
    if (forceRefresh) {
      _retryScheduler.reset();
      if (state.stores.isEmpty && state.status != ShopStoresStatus.loading) {
        emit(const ShopStoresState.loading());
      }
    }
    _retryScheduler.cancel();
    return _inFlight ??= _load().whenComplete(() => _inFlight = null);
  }

  bool get _canLoadForCurrentSession {
    final storage = _storage;
    if (storage == null) return true;
    if (storage.isLoggingOut) return false;
    final role = storage.getUserRole();
    return role == null || role == 'customer';
  }

  Future<void> _load() async {
    final generation = _storage?.sessionGeneration;
    if (!_canLoadForCurrentSession) return;
    final result = await _getStoresUseCase.call();
    if (isClosed) return;
    if (generation != null && _storage != null && !_storage.isCurrentSession(generation)) {
      return;
    }
    if (!_canLoadForCurrentSession) return;
    switch (result) {
      case Success(data: final stores):
        _retryScheduler.reset();
        _syncedFromNetwork = true;
        unawaited(_persistCache(stores));
        emit(ShopStoresState.loaded(stores));
      case Failure(message: final message):
        if (state.stores.isEmpty) {
          emit(ShopStoresState.failed(message));
        }
        _retryScheduler.schedule(() {
          if (!isClosed && _canLoadForCurrentSession) load(forceRefresh: false);
        });
    }
  }

  @override
  Future<void> close() {
    removeSessionInvalidationListener(_storage, reset);
    _retryScheduler.dispose();
    return super.close();
  }
}
