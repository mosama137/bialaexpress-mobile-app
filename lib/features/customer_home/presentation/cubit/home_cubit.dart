import 'dart:async';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../../customer_history/data/orders_history_store.dart';
import '../../../customer_history/domain/usecases/list_orders_usecase.dart';
import 'home_state.dart';

@injectable
class HomeCubit extends Cubit<HomeState> {
  final ListOrdersUseCase _listOrdersUseCase;
  final OrdersHistoryStore _store;
  late final StreamSubscription<void> _sub;

  HomeCubit(this._listOrdersUseCase, this._store) : super(const HomeInitial()) {
    _sub = _store.onOrderCreated.listen((_) => loadRecentActivities());
  }

  Future<void> loadRecentActivities() async {
    final result = await _listOrdersUseCase.call(page: 1, limit: 3);
    if (result case Success(data: final summaries)) {
      final orders = summaries
          .map(
            (s) => s.toHistoryOrder().copyWith(
              details:
                  s.toHistoryOrder().details ?? _store.detailFor(s.id)?.details,
            ),
          )
          .toList();
      emit(HomeLoaded(orders));
    } else if (state is HomeInitial) {
      // On initial load failure, unfreeze the shimmer skeleton by emitting
      // an empty list so the standard empty state is shown.
      emit(const HomeLoaded([]));
    }
    // On subsequent failure, keep whatever was last shown rather than clearing the home screen.
  }

  @override
  Future<void> close() {
    _sub.cancel();
    return super.close();
  }
}
