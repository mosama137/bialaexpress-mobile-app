import '../../../../core/network/result.dart';
import '../entities/auth_user.dart';
import '../entities/otp_result.dart';

abstract class AuthRepository {
  Future<Result<void>> requestOtp(String phoneNumber);
  Future<Result<OtpResult>> verifyOtp(String phoneNumber, String otp);
  Future<Result<AuthUser>> completeRegistration(
    String registrationToken,
    String fullName,
    String address, {
    String? serviceAreaId,
    String? suggestedAreaName,
  });
  Future<Result<void>> deleteAccount();
}
