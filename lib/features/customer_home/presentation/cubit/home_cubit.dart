import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../../../core/utils/retry_scheduler.dart';
import '../../../customer_history/data/orders_history_store.dart';
import '../../../customer_history/domain/usecases/list_orders_usecase.dart';
import 'home_state.dart';

@injectable
class HomeCubit extends Cubit<HomeState> {
  final ListOrdersUseCase _listOrdersUseCase;
  final OrdersHistoryStore _store;
  final RetryScheduler _retryScheduler;
  late final StreamSubscription<void> _sub;

  HomeCubit(
    this._listOrdersUseCase,
    this._store, [
    @ignoreParam RetryScheduler? retryScheduler,
  ]) : _retryScheduler = retryScheduler ?? RetryScheduler(maxAttempts: 3),
       super(const HomeInitial()) {
    _sub = _store.onOrderCreated.listen((_) => loadRecentActivities());
  }

  Future<void> loadRecentActivities({bool isRetry = false}) async {
    if (!isRetry) {
      _retryScheduler.reset();
    } else {
      _retryScheduler.cancel();
    }
    final result = await _listOrdersUseCase.call(page: 1, limit: 3);
    if (isClosed) return;
    if (result case Success(data: final summaries, cachedAt: final cachedAt)) {
      final orders = summaries
          .map(
            (s) => s.toHistoryOrder().copyWith(
              details:
                  s.toHistoryOrder().details ?? _store.detailFor(s.id)?.details,
            ),
          )
          .toList();
      emit(HomeLoaded(orders));
      if (cachedAt != null) {
        _retryScheduler.schedule(() {
          if (!isClosed) loadRecentActivities(isRetry: true);
        });
      } else {
        _retryScheduler.reset();
      }
    } else {
      if (state is HomeInitial) {
        // On initial load failure, unfreeze the shimmer skeleton by emitting
        // an empty list so the standard empty state is shown.
        emit(const HomeLoaded([]));
      }
      _retryScheduler.schedule(() {
        if (!isClosed) loadRecentActivities(isRetry: true);
      });
    }
    // On subsequent failure, keep whatever was last shown rather than clearing the home screen.
  }

  @override
  Future<void> close() {
    _retryScheduler.dispose();
    _sub.cancel();
    return super.close();
  }
}
