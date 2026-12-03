import 'dart:async';

import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../domain/usecases/get_pricing_usecase.dart';
import 'pricing_state.dart';

/// Shared by the shop and shipping screens — one fetch, cached for the cubit's lifetime.
@lazySingleton
class PricingCubit extends Cubit<PricingState> {
  final GetPricingUseCase _getPricingUseCase;
  Timer? _retryTimer;

  PricingCubit(this._getPricingUseCase) : super(PricingInitial()) {
    load();
  }

  void reset() {
    _retryTimer?.cancel();
    if (!isClosed) emit(PricingInitial());
  }

  Future<void> load({bool force = false}) async {
    if (state is PricingLoading || (!force && state is PricingLoaded)) return;
    _retryTimer?.cancel();
    emit(PricingLoading());
    final result = await _getPricingUseCase.call();
    if (isClosed) return;
    switch (result) {
      case Success(data: final pricing):
        emit(PricingLoaded(pricing));
      case Failure(message: final message):
        emit(PricingError(message));
        _retryTimer = Timer(const Duration(seconds: 2), () {
          if (!isClosed) load(force: true);
        });
    }
  }

  @override
  Future<void> close() {
    _retryTimer?.cancel();
    return super.close();
  }
}
