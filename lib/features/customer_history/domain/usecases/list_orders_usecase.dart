import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../entities/remote_order_summary.dart';
import '../repositories/order_repository.dart';

@injectable
class ListOrdersUseCase {
  final OrderRepository _repository;
  ListOrdersUseCase(this._repository);

  Future<Result<List<RemoteOrderSummary>>> call({
    int page = 1,
    int limit = 20,
    String? status,
  }) => _repository.listOrders(page: page, limit: limit, status: status);
}
