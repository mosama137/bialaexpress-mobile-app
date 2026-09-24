import 'package:dio/dio.dart';
import 'package:injectable/injectable.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/services/fcm_service.dart';
import '../../domain/entities/otp_result.dart';
import '../models/auth_response_model.dart';

abstract class AuthRemoteDataSource {
  Future<void> requestOtp(String phoneNumber);
  Future<OtpResult> verifyOtp(String phoneNumber, String otp);
  Future<AuthResponseModel> completeRegistration(
    String registrationToken,
    String fullName,
    String address,
  );
  Future<void> deleteAccount();
}

@LazySingleton(as: AuthRemoteDataSource)
class AuthRemoteDataSourceImpl implements AuthRemoteDataSource {
  final ApiClient _apiClient;
  final FcmService _fcmService;
  AuthRemoteDataSourceImpl(this._apiClient, this._fcmService);

  @override
  Future<void> requestOtp(String phoneNumber) async {
    await _apiClient.dio.post(
      ApiEndpoints.requestOtp,
      data: {'phoneNumber': phoneNumber, 'clientType': 'mobile'},
      options: Options(receiveTimeout: const Duration(seconds: 130)),
    );
  }

  @override
  Future<OtpResult> verifyOtp(String phoneNumber, String otp) async {
    final response = await _apiClient.dio.post(
      ApiEndpoints.verifyOtp,
      data: {
        'phoneNumber': phoneNumber,
        'otp': otp,
        'clientType': 'mobile',
        if (_fcmService.cachedToken != null)
          'fcmToken': _fcmService.cachedToken,
      },
    );
    final data = response.data['data'] as Map<String, dynamic>;
    switch (data['nextStep']) {
      case 'HOME':
        return OtpSession(AuthResponseModel.fromJson(data).toEntity());
      case 'COMPLETE_PROFILE':
        final token = data['registrationToken'] as String;
        if (token.isEmpty) {
          throw const FormatException('Missing registration credential');
        }
        return OtpCompleteProfile(token);
      default:
        throw const FormatException('Unknown auth step');
    }
  }

  @override
  Future<AuthResponseModel> completeRegistration(
    String registrationToken,
    String fullName,
    String address,
  ) async {
    final response = await _apiClient.dio.post(
      ApiEndpoints.completeRegistration,
      data: {
        'registrationToken': registrationToken,
        'fullName': fullName.trim(),
        'address': address.trim(),
        if (_fcmService.cachedToken != null)
          'fcmToken': _fcmService.cachedToken,
      },
    );
    return AuthResponseModel.fromJson(
      response.data['data'] as Map<String, dynamic>,
    );
  }

  @override
  Future<void> deleteAccount() async {
    await _apiClient.dio.delete(ApiEndpoints.deleteAccount);
  }
}
