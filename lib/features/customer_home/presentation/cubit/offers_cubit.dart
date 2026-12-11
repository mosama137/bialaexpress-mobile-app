import 'dart:async';

import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/result.dart';
import '../../../../core/utils/retry_scheduler.dart';
import '../../../customer_products/domain/entities/catalog_product.dart';
import '../../../customer_products/domain/repositories/products_repository.dart';
import '../../data/offers_cache_store.dart';

class OffersState extends Equatable {
  final List<CatalogProduct> offers;
  final bool isLoading;
  final String? errorMessage;

  const OffersState({
    this.offers = const [],
    this.isLoading = true,
    this.errorMessage,
  });

  bool get hasOffers => offers.isNotEmpty;

  OffersState copyWith({
    List<CatalogProduct>? offers,
    bool? isLoading,
    String? errorMessage,
    bool clearError = false,
  }) => OffersState(
    offers: offers ?? this.offers,
    isLoading: isLoading ?? this.isLoading,
    errorMessage: clearError ? null : (errorMessage ?? this.errorMessage),
  );

  @override
  List<Object?> get props => [offers, isLoading, errorMessage];
}

class OffersCubit extends Cubit<OffersState> {
  final ProductsRepository? _repository;
  final OffersCacheStore? _cacheStore;
  final RetryScheduler _retryScheduler;
  final bool _shuffleOnLoad;

  OffersCubit({
    ProductsRepository? repository,
    OffersCacheStore? cacheStore,
    RetryScheduler? retryScheduler,
    List<CatalogProduct>? initialOffers,
    bool shuffleOnLoad = true,
  }) : _repository = repository,
       _cacheStore = cacheStore,
       _retryScheduler = retryScheduler ?? RetryScheduler(maxAttempts: 3),
       _shuffleOnLoad = shuffleOnLoad,
       super(_buildInitialState(initialOffers, cacheStore, shuffleOnLoad));

  static OffersState _buildInitialState(
    List<CatalogProduct>? initialOffers,
    OffersCacheStore? cacheStore,
    bool shuffleOnLoad,
  ) {
    if (initialOffers != null && initialOffers.isNotEmpty) {
      return OffersState(
        offers: List<CatalogProduct>.from(initialOffers),
        isLoading: false,
      );
    }
    final cached = cacheStore?.readActiveOffers() ?? const [];
    if (cached.isNotEmpty) {
      final list = List<CatalogProduct>.from(cached);
      if (shuffleOnLoad) list.shuffle();
      return OffersState(offers: list, isLoading: false);
    }
    return const OffersState(isLoading: true);
  }

  Future<void> reload({bool isRetry = false}) async {
    if (!isRetry) {
      _retryScheduler.reset();
    } else {
      _retryScheduler.cancel();
    }
    final repo = _repository;
    if (repo == null) {
      if (!isClosed) emit(state.copyWith(isLoading: false));
      return;
    }
    if (state.offers.isEmpty && !state.isLoading && !isClosed) {
      emit(state.copyWith(isLoading: true, clearError: true));
    }
    try {
      final result = await repo.getOffers();
      if (isClosed) return;
      switch (result) {
        case Success(data: final offers):
          _retryScheduler.reset();
          if (_cacheStore != null) {
            unawaited(_cacheStore.saveOffers(offers));
          }
          final next = List<CatalogProduct>.from(offers);
          if (_shuffleOnLoad) next.shuffle();
          emit(OffersState(offers: next, isLoading: false));
        case Failure(message: final msg):
          emit(
            state.copyWith(
              isLoading: false,
              errorMessage: state.offers.isEmpty ? msg : null,
            ),
          );
          _retryScheduler.schedule(() {
            if (!isClosed) unawaited(reload(isRetry: true));
          });
      }
    } catch (_) {
      if (isClosed) return;
      emit(
        state.copyWith(
          isLoading: false,
          errorMessage: state.offers.isEmpty ? 'تعذر تحميل العروض حالياً' : null,
        ),
      );
      _retryScheduler.schedule(() {
        if (!isClosed) unawaited(reload(isRetry: true));
      });
    }
  }

  @override
  Future<void> close() {
    _retryScheduler.dispose();
    return super.close();
  }
}
