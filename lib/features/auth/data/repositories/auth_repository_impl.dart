import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../../../../core/network/installed_app_headers.dart';
import '../../domain/entities/auth_user.dart';
import '../../domain/entities/otp_result.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/auth_remote_datasource.dart';

@LazySingleton(as: AuthRepository)
class AuthRepositoryImpl implements AuthRepository {
  final AuthRemoteDataSource _remote;
  AuthRepositoryImpl(this._remote);

  Future<Result<T>> _run<T>(
    Future<T> Function() action, {
    bool registration = false,
  }) async {
    try {
      return Success(await action());
    } on DioException catch (e) {
      if (e.error == InstalledAppHeaders.unavailableCode) {
        return const Failure(
          InstalledAppHeaders.unavailableMessage,
          code: InstalledAppHeaders.unavailableCode,
        );
      }
      final data = e.response?.data;
      final code = data is Map ? data['error'] as String? : null;
      final message = data is Map ? data['message'] as String? : null;
      final retry = int.tryParse(
        e.response?.headers.value('retry-after') ?? '',
      );
      final mappedMessage = switch (code) {
        'OTP_EXPIRED' => 'انتهت صلاحية رمز التحقق، أعد إرسال رمز جديد',
        'OTP_ALREADY_USED' =>
          'تم استخدام رمز التحقق بالفعل، أعد إرسال رمز جديد',
        'OTP_ATTEMPTS_EXCEEDED' =>
          'تجاوزت عدد محاولات التحقق، أعد إرسال رمز جديد بعد انتهاء المهلة',
        'ACCOUNT_DISABLED' => 'الحساب موقوف، تواصل مع الدعم',
        'ACCOUNT_DELETED' => 'تم حذف هذا الحساب، تواصل مع الدعم',
        _ => null,
      };
      final connectionFailure =
          e.type == DioExceptionType.connectionError ||
          e.type == DioExceptionType.connectionTimeout ||
          e.type == DioExceptionType.sendTimeout ||
          e.type == DioExceptionType.receiveTimeout;
      return Failure(
        mappedMessage ??
            (message != null && RegExp(r'[؀-ۿ]').hasMatch(message)
                ? message
                : connectionFailure
                ? 'تعذر الاتصال، تحقق من الإنترنت وحاول مرة أخرى'
                : 'تعذر إتمام الطلب، حاول مرة أخرى'),
        code:
            code ??
            (registration && [401, 403, 410].contains(e.response?.statusCode)
                ? 'REGISTRATION_EXPIRED'
                : (e.response?.statusCode == 401 ? 'UNAUTHORIZED' : null)),
        retryAfterSeconds: retry != null && retry >= 0 ? retry : null,
      );
    } catch (_) {
      return const Failure('حدث خطأ غير متوقع، حاول مرة أخرى');
    }
  }

  @override
  Future<Result<void>> requestOtp(String phoneNumber) =>
      _run(() => _remote.requestOtp(phoneNumber));
  @override
  Future<Result<OtpResult>> verifyOtp(String phoneNumber, String otp) =>
      _run(() => _remote.verifyOtp(phoneNumber, otp));
  @override
  Future<Result<AuthUser>> completeRegistration(
    String registrationToken,
    String fullName,
    String address, {
    String? serviceAreaId,
    String? suggestedAreaName,
  }) => _run(
    () async => (await _remote.completeRegistration(
      registrationToken,
      fullName,
      address,
      serviceAreaId: serviceAreaId,
      suggestedAreaName: suggestedAreaName,
    )).toEntity(),
    registration: true,
  );
  @override
  Future<Result<void>> deleteAccount() => _run(_remote.deleteAccount);
}
