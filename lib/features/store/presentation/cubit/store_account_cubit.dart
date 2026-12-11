import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/models/store_summary.dart';
import '../../../../core/network/result.dart';
import '../../../../core/services/storage_service.dart';
import '../../domain/repositories/store_repository.dart';

class StoreAccountState extends Equatable {
  final StoreSummary? store;
  final bool loading;
  final String? error;

  const StoreAccountState({
    this.store,
    this.loading = false,
    this.error,
  });

  StoreAccountState copyWith({
    StoreSummary? store,
    bool? loading,
    String? error,
    bool clearError = false,
  }) => StoreAccountState(
    store: store ?? this.store,
    loading: loading ?? this.loading,
    error: clearError ? null : (error ?? this.error),
  );

  @override
  List<Object?> get props => [store, loading, error];
}

class StoreAccountCubit extends Cubit<StoreAccountState> {
  final StoreRepository _repository;
  final StorageService _storage;

  StoreAccountCubit(this._repository, this._storage)
      : super(StoreAccountState(store: _storage.getStoreSummary()));

  Future<void> refreshProfile() async {
    if (isClosed) return;
    emit(state.copyWith(loading: true, clearError: true));
    final res = await _repository.getProfile();
    if (isClosed) return;
    switch (res) {
      case Success(data: final store):
        await _storage.saveRoleMetadata(store: store, updateStore: true);
        if (!isClosed) {
          emit(StoreAccountState(store: store, loading: false));
        }
      case Failure(message: final msg):
        emit(state.copyWith(loading: false, error: msg));
    }
  }
}
