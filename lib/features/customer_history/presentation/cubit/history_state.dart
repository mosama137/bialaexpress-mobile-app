import 'package:equatable/equatable.dart';
import '../../domain/entities/history_order.dart';

abstract class HistoryState extends Equatable {
  const HistoryState();

  @override
  List<Object?> get props => [];
}

class HistoryInitial extends HistoryState {}

class HistoryLoading extends HistoryState {}

class HistorySuccess extends HistoryState {
  final List<HistoryOrder> orders;
  final bool hasMore;
  final bool isLoadingMore;
  final DateTime? cachedAt;

  /// One-shot snackbar message (e.g. a cancel attempt that failed because the
  /// order already moved past a cancellable state). [snackbarToken] changes
  /// on every new message so `BlocListener` always fires, even for repeats.
  final String? snackbarMessage;
  final int snackbarToken;

  const HistorySuccess(
    this.orders, {
    this.hasMore = false,
    this.isLoadingMore = false,
    this.cachedAt,
    this.snackbarMessage,
    this.snackbarToken = 0,
  });

  HistorySuccess copyWith({
    List<HistoryOrder>? orders,
    bool? hasMore,
    bool? isLoadingMore,
    DateTime? cachedAt,
    String? snackbarMessage,
  }) {
    return HistorySuccess(
      orders ?? this.orders,
      hasMore: hasMore ?? this.hasMore,
      isLoadingMore: isLoadingMore ?? this.isLoadingMore,
      cachedAt: cachedAt ?? this.cachedAt,
      snackbarMessage: snackbarMessage,
      snackbarToken: snackbarMessage != null ? snackbarToken + 1 : snackbarToken,
    );
  }

  @override
  List<Object?> get props => [orders, hasMore, isLoadingMore, cachedAt, snackbarToken];
}

class HistoryError extends HistoryState {
  final String message;

  const HistoryError(this.message);

  @override
  List<Object?> get props => [message];
}
