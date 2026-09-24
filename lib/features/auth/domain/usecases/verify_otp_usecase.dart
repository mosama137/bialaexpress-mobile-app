import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/auth_repository.dart';
import '../entities/otp_result.dart';

@injectable
class VerifyOtpUseCase {
  final AuthRepository _repository;
  VerifyOtpUseCase(this._repository);

  Future<Result<OtpResult>> call(String phoneNumber, String otp) {
    return _repository.verifyOtp(phoneNumber, otp);
  }
}
