import '../../../../core/network/result.dart';
import '../entities/shop_store.dart';

abstract class StoresRepository {
  Future<Result<List<ShopStore>>> getStores();
}
