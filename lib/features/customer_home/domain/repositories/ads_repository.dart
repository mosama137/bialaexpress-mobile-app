import '../../../../core/network/result.dart';
import '../entities/ad.dart';

abstract class AdsRepository {
  Future<Result<List<Ad>>> getAds();
}
