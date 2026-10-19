import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../entities/shop_store.dart';
import '../repositories/stores_repository.dart';

@injectable
class GetStoresUseCase {
  final StoresRepository _repository;
  GetStoresUseCase(this._repository);

  Future<Result<List<ShopStore>>> call() => _repository.getStores();
}
