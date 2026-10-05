import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../domain/usecases/get_pricing_usecase.dart';
import 'pricing_state.dart';

/// Shared by the shop and shipping screens — one fetch, cached for the cubit's lifetime.
@lazySingleton
class PricingCubit extends Cubit<PricingState> {
  final GetPricingUseCase _getPricingUseCase;

  PricingCubit(this._getPricingUseCase) : super(PricingInitial()) {
    load();
  }

  Future<void> load({bool force = false}) async {
    if (state is PricingLoading || (!force && state is PricingLoaded)) return;
    emit(PricingLoading());
    final result = await _getPricingUseCase.call();
    switch (result) {
      case Success(data: final pricing):
        emit(PricingLoaded(pricing));
      case Failure(message: final message):
        emit(PricingError(message));
    }
  }
}
