import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../entities/ad.dart';
import '../repositories/ads_repository.dart';

@injectable
class GetAdsUseCase {
  final AdsRepository _repository;
  GetAdsUseCase(this._repository);

  Future<Result<List<Ad>>> call() => _repository.getAds();
}
