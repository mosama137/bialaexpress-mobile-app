import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../domain/entities/shop_store.dart';
import '../../domain/repositories/stores_repository.dart';
import '../datasources/stores_remote_datasource.dart';

@LazySingleton(as: StoresRepository)
class StoresRepositoryImpl implements StoresRepository {
  final StoresRemoteDataSource _remote;
  StoresRepositoryImpl(this._remote);

  @override
  Future<Result<List<ShopStore>>> getStores() async {
    try {
      final models = await _remote.getStores();
      return Success(
        models
            .map(
              (m) => ShopStore(
                id: m.id,
                category: m.category,
                name: m.name,
                whatsappNumber: m.whatsappNumber,
                isOpen: m.isOpen,
                imgUrl: m.imgUrl,
                openTime: m.openTime,
                closeTime: m.closeTime,
              ),
            )
            .toList(),
      );
    } catch (e) {
      return Failure(_mapError(e));
    }
  }

  String _mapError(Object error) {
    if (error is DioException) {
      if (error.type == DioExceptionType.connectionError ||
          error.type == DioExceptionType.connectionTimeout ||
          error.type == DioExceptionType.receiveTimeout ||
          error.type == DioExceptionType.sendTimeout) {
        return 'تحقق من اتصال الإنترنت';
      }
    }
    return 'تعذر تحميل أسماء المتاجر';
  }
}
