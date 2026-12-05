import 'package:equatable/equatable.dart';
import 'package:flutter_bloc/flutter_bloc.dart';

import '../../../../core/network/result.dart';
import '../../../../core/services/fcm_service.dart';
import '../../data/datasources/store_remote_datasource.dart';
import '../../data/models/store_models.dart';

class StoreOrdersState extends Equatable {
  final List<StoreOrderModel> activeOrders;
  final List<StoreOrderModel> historyOrders;
  final bool loadingActive;
  final bool loadingHistory;
  final String? error;
  final Set<int> preparingIds;

  const StoreOrdersState({
    this.activeOrders = const [],
    this.historyOrders = const [],
    this.loadingActive = false,
    this.loadingHistory = false,
    this.error,
    this.preparingIds = const {},
  });

  StoreOrdersState copyWith({
    List<StoreOrderModel>? activeOrders,
    List<StoreOrderModel>? historyOrders,
    bool? loadingActive,
    bool? loadingHistory,
    String? error,
    bool clearError = false,
    Set<int>? preparingIds,
  }) => StoreOrdersState(
    activeOrders: activeOrders ?? this.activeOrders,
    historyOrders: historyOrders ?? this.historyOrders,
    loadingActive: loadingActive ?? this.loadingActive,
    loadingHistory: loadingHistory ?? this.loadingHistory,
    error: clearError ? null : (error ?? this.error),
    preparingIds: preparingIds ?? this.preparingIds,
  );

  @override
  List<Object?> get props => [
    activeOrders,
    historyOrders,
    loadingActive,
    loadingHistory,
    error,
    preparingIds,
  ];
}

class StoreOrdersCubit extends Cubit<StoreOrdersState> {
  final StoreRemoteDataSource _dataSource;
  final FcmService _fcmService;

  StoreOrdersCubit(this._dataSource, this._fcmService)
    : super(const StoreOrdersState()) {
    _fcmService.storeOrdersChanged.addListener(_onFcmOrdersChanged);
  }

  void _onFcmOrdersChanged() {
    if (!isClosed) {
      loadActive(silent: true);
    }
  }

  Future<void> loadAll() async {
    await Future.wait([loadActive(), loadHistory()]);
  }

  Future<void> loadActive({bool silent = false}) async {
    if (!silent) {
      emit(state.copyWith(loadingActive: true, clearError: true));
    }
    final res = await _dataSource.getOrders(tab: 'active');
    if (isClosed) return;
    switch (res) {
      case Success(data: final orders):
        emit(
          state.copyWith(
            activeOrders: orders,
            loadingActive: false,
            clearError: true,
          ),
        );
      case Failure(message: final message):
        emit(state.copyWith(loadingActive: false, error: message));
    }
  }

  Future<void> loadHistory({bool silent = false}) async {
    if (!silent) {
      emit(state.copyWith(loadingHistory: true, clearError: true));
    }
    final res = await _dataSource.getOrders(tab: 'history');
    if (isClosed) return;
    switch (res) {
      case Success(data: final orders):
        emit(
          state.copyWith(
            historyOrders: orders,
            loadingHistory: false,
            clearError: true,
          ),
        );
      case Failure(message: final message):
        emit(state.copyWith(loadingHistory: false, error: message));
    }
  }

  /// Marks [shopOrderId] as prepared; returns `null` on success or Arabic error.
  Future<String?> markPrepared(int shopOrderId) async {
    if (state.preparingIds.contains(shopOrderId)) return null;
    final nextPreparing = Set<int>.from(state.preparingIds)..add(shopOrderId);
    emit(state.copyWith(preparingIds: nextPreparing));

    final res = await _dataSource.markOrderPrepared(shopOrderId);
    if (isClosed) return null;

    final afterPreparing = Set<int>.from(state.preparingIds)..remove(shopOrderId);
    switch (res) {
      case Success(data: final preparedAt):
        final updatedActive = state.activeOrders
            .map(
              (o) => o.shopOrderId == shopOrderId
                  ? o.copyWith(preparedAt: preparedAt)
                  : o,
            )
            .toList();
        emit(
          state.copyWith(
            activeOrders: updatedActive,
            preparingIds: afterPreparing,
          ),
        );
        return null;
      case Failure(message: final message):
        emit(state.copyWith(preparingIds: afterPreparing));
        return message;
    }
  }

  @override
  Future<void> close() {
    _fcmService.storeOrdersChanged.removeListener(_onFcmOrdersChanged);
    return super.close();
  }
}
