import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/network/result.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/utils/retry_scheduler.dart';
import '../../domain/usecases/get_pricing_usecase.dart';
import 'pricing_state.dart';

/// Shared by the shop and shipping screens — one fetch, cached for the cubit's lifetime.
@lazySingleton
class PricingCubit extends Cubit<PricingState> {
  final GetPricingUseCase _getPricingUseCase;
  final StorageService? _storage;
  final RetryScheduler _retryScheduler;

  PricingCubit(
    this._getPricingUseCase, [
    @ignoreParam StorageService? storage,
  ]) : _storage = storage ??
            (getIt.isRegistered<StorageService>() ? getIt<StorageService>() : null),
       _retryScheduler = RetryScheduler(),
       super(PricingInitial()) {
    addSessionInvalidationListener(_storage, reset);
    load();
  }

  void reset() {
    _retryScheduler.reset();
    if (!isClosed) emit(PricingInitial());
  }

  Future<void> load({bool force = false}) async {
    if (state is PricingLoading || (!force && state is PricingLoaded)) return;
    if (force) _retryScheduler.reset();
    _retryScheduler.cancel();
    emit(PricingLoading());
    final result = await _getPricingUseCase.call();
    if (isClosed) return;
    switch (result) {
      case Success(data: final pricing):
        _retryScheduler.reset();
        emit(PricingLoaded(pricing));
      case Failure(message: final message):
        emit(PricingError(message));
        _retryScheduler.schedule(() {
          if (!isClosed) load(force: false);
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
