import 'package:injectable/injectable.dart';
import '../../../../core/network/map_dio_error.dart';
import '../../../../core/network/result.dart';
import '../../domain/entities/ad.dart';
import '../../domain/repositories/ads_repository.dart';
import '../datasources/ads_remote_datasource.dart';

@LazySingleton(as: AdsRepository)
class AdsRepositoryImpl implements AdsRepository {
  final AdsRemoteDataSource _remote;
  AdsRepositoryImpl(this._remote);

  @override
  Future<Result<List<Ad>>> getAds() async {
    try {
      final models = await _remote.getAds();
      final ads = models
          .where((m) => m.isActive)
          .map((m) => Ad(id: m.id, imgUrl: m.imgUrl))
          .toList();
      return Success(ads);
    } catch (e) {
      return Failure(mapDioError(e, fallbackMessage: 'تعذر تحميل الإعلانات'));
    }
  }
}
