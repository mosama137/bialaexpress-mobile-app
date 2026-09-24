import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/auth_repository.dart';

@injectable
class RequestOtpUseCase {
  final AuthRepository _repository;
  RequestOtpUseCase(this._repository);

  Future<Result<void>> call(String phoneNumber) {
    return _repository.requestOtp(phoneNumber);
  }
}
