import 'dart:async';
import 'dart:convert';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/network/result.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/utils/retry_scheduler.dart';
import '../../data/models/client_pricing_model.dart';
import '../../domain/entities/client_pricing.dart';
import '../../domain/usecases/get_pricing_usecase.dart';
import 'pricing_state.dart';

/// Shared by the shop and shipping screens — hydrates immediately from the last
/// cached pricing for the user's service area, then refreshes in the background
/// without clobbering valid pricing on a transient network hiccup.
@lazySingleton
class PricingCubit extends Cubit<PricingState> {
  final GetPricingUseCase _getPricingUseCase;
  final StorageService? _storage;
  final RetryScheduler _retryScheduler;
  Future<void>? _inFlight;
  bool _syncedFromNetwork = false;

  PricingCubit(
    this._getPricingUseCase, [
    @ignoreParam StorageService? storage,
    @ignoreParam RetryScheduler? retryScheduler,
  ]) : _storage = storage ??
            (getIt.isRegistered<StorageService>() ? getIt<StorageService>() : null),
       _retryScheduler = retryScheduler ?? RetryScheduler(),
       super(_initialStateFromCache(
         storage ??
             (getIt.isRegistered<StorageService>()
                 ? getIt<StorageService>()
                 : null),
       )) {
    addSessionInvalidationListener(_storage, reset);
    load();
  }

  static PricingState _initialStateFromCache(StorageService? storage) {
    final raw = storage?.getClientPricingJson();
    if (raw == null || raw.isEmpty) return PricingInitial();
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) return PricingInitial();
      final pricing = ClientPricingModel.fromJson(decoded).toEntity();
      final userAreaId = storage?.getServiceAreaId();
      if (userAreaId != null &&
          userAreaId.isNotEmpty &&
          pricing.serviceAreaId != null &&
          pricing.serviceAreaId != userAreaId) {
        return PricingInitial();
      }
      return PricingLoaded(pricing);
    } catch (_) {
      return PricingInitial();
    }
  }

  Future<void> _persistCache(ClientPricing pricing) async {
    final storage = _storage;
    if (storage == null) return;
    try {
      final json = ClientPricingModel.fromEntity(pricing).toJson();
      await storage.saveClientPricingJson(jsonEncode(json));
    } catch (_) {
      // Non-critical cache write failure.
    }
  }

  void reset() {
    _retryScheduler.reset();
    _inFlight = null;
    _syncedFromNetwork = false;
    if (!isClosed) emit(PricingInitial());
  }

  Future<void> load({bool force = false}) {
    if (!force && _syncedFromNetwork && state is PricingLoaded) {
      return Future.value();
    }
    if (_inFlight != null) return _inFlight!;
    if (force) _retryScheduler.reset();
    _retryScheduler.cancel();
    if (state is! PricingLoaded) {
      emit(PricingLoading());
    }
    final future = _load();
    _inFlight = future;
    return future.whenComplete(() {
      if (identical(_inFlight, future)) _inFlight = null;
    });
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
    final result = await _getPricingUseCase.call();
    if (isClosed) return;
    if (generation != null && _storage != null && !_storage.isCurrentSession(generation)) {
      return;
    }
    if (!_canLoadForCurrentSession) return;
    switch (result) {
      case Success(data: final pricing):
        _retryScheduler.reset();
        _syncedFromNetwork = true;
        unawaited(_persistCache(pricing));
        emit(PricingLoaded(pricing));
      case Failure(message: final message):
        if (state is! PricingLoaded) {
          emit(PricingError(message));
        }
        _retryScheduler.schedule(() {
          if (!isClosed && _canLoadForCurrentSession) load(force: false);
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
