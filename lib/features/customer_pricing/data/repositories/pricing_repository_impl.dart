import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../domain/entities/client_pricing.dart';
import '../../domain/repositories/pricing_repository.dart';
import '../datasources/pricing_remote_datasource.dart';

@LazySingleton(as: PricingRepository)
class PricingRepositoryImpl implements PricingRepository {
  final PricingRemoteDataSource _remote;
  PricingRepositoryImpl(this._remote);

  @override
  Future<Result<ClientPricing>> getPricing() async {
    try {
      final model = await _remote.getPricing();
      return Success(model.toEntity());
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
    return 'تعذر تحميل الأسعار';
  }
}
