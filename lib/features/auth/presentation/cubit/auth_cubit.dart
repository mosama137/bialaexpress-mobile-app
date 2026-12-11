import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/result.dart';
import '../../../../core/services/fcm_service.dart';
import '../../../../core/services/role_switch_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/services/whats_new_release.dart';
import '../../../../core/storage/token_storage.dart';
import '../../../driver_home/domain/usecases/update_status_usecase.dart';
import '../../domain/entities/auth_user.dart';
import '../../domain/entities/otp_result.dart';
import '../../domain/usecases/complete_registration_usecase.dart';
import '../../domain/usecases/request_otp_usecase.dart';
import '../../domain/usecases/verify_otp_usecase.dart';
import '../../../../core/utils/app_regex.dart';
import 'auth_state.dart';

@injectable
class AuthCubit extends Cubit<AuthState> {
  final CompleteRegistrationUseCase _completeRegistration;
  final VerifyOtpUseCase _verifyOtpUseCase;
  final RequestOtpUseCase _requestOtp;
  final TokenStorage _tokenStorage;
  final StorageService _storageService;

  DateTime? _otpRetryAt;
  DateTime? get otpRetryAt => _otpRetryAt;
  String? _phoneNumber;
  String? get phoneNumber => _phoneNumber;
  String? _registrationToken;
  bool get needsProfile => _registrationToken != null;
  bool _needsOtpResend = false;
  bool get needsOtpResend => _needsOtpResend;
  bool get isBusy =>
      state is AuthLoading || state is OtpSending || state is OtpVerifying;
  // Global resend cooldown (V1): a single 30-minute deadline shared across all
  // phone numbers on this device, matching the server's phone + device
  // COOLDOWN. Persisted in StorageService so restarting the app preserves it.
  DateTime? _globalRetryAt;

  bool get hasActiveCooldown {
    final deadline = _effectiveGlobalRetryAt();
    return deadline != null && clock.now().isBefore(deadline);
  }

  DateTime? _effectiveGlobalRetryAt() {
    final persisted = _storageService.getOtpRetryAt();
    _globalRetryAt = _latestDeadline(_globalRetryAt, persisted);
    return _globalRetryAt;
  }

  void _updateGlobalRetryAt(DateTime? next) {
    final updated = _latestDeadline(_effectiveGlobalRetryAt(), next);
    _globalRetryAt = updated;
    if (updated != null) {
      unawaited(_storageService.saveOtpRetryAt(updated));
    }
  }

  AuthCubit(
    this._completeRegistration,
    this._verifyOtpUseCase,
    this._requestOtp,
    this._tokenStorage,
    this._storageService,
  ) : super(const AuthInitial()) {
    _globalRetryAt = _storageService.getOtpRetryAt();
  }

  void restart() {
    if (isBusy) return;
    _phoneNumber = null;
    _registrationToken = null;
    _otpRetryAt = null;
    _needsOtpResend = false;
    // Intentionally keep _globalRetryAt: going back and entering a different
    // number must still respect the 30-minute cooldown.
    emit(const AuthInitial());
  }

  Future<void> completeProfile(
    String fullName,
    String address, {
    String? serviceAreaId,
    String? suggestedAreaName,
  }) async {
    if (isClosed || isBusy || _registrationToken == null) return;
    final name = fullName.trim();
    final savedAddress = address.trim();
    if (name.isEmpty ||
        name.length > 50 ||
        savedAddress.isEmpty ||
        savedAddress.length > 255) {
      emit(const AuthError('أدخل الاسم (حتى 50 حرفاً) والعنوان (حتى 255 حرفاً)'));
      return;
    }
    if (serviceAreaId == null || serviceAreaId.trim().isEmpty) {
      emit(const AuthError('يرجى اختيار منطقتك أولاً'));
      return;
    }
    if (serviceAreaId == 'OTHER' &&
        (suggestedAreaName == null || suggestedAreaName.trim().length < 2)) {
      emit(const AuthError('يرجى كتابة اسم منطقتك لاقتراحها'));
      return;
    }
    emit(const AuthLoading());
    try {
      final result = await _completeRegistration(
        _registrationToken!,
        name,
        savedAddress,
        serviceAreaId: serviceAreaId,
        suggestedAreaName: suggestedAreaName,
      );
      if (isClosed) return;
      if (result is Failure<AuthUser> &&
          (result.code == 'UNAUTHORIZED' ||
              (result.code ?? '').contains('REGISTRATION') ||
              (result.code ?? '').contains('TOKEN'))) {
        _registrationToken = null;
        _phoneNumber = null;
        emit(
          const AuthError('انتهت صلاحية التحقق، أدخل رقم الهاتف للبدء من جديد'),
        );
        return;
      }
      if (result is Success<AuthUser> && result.data.role != 'USER') {
        emit(const AuthError('تعذر إنشاء الحساب'));
        return;
      }
      if (result is Success<AuthUser>) {
        // Brand-new customers registering on this version already start on the
        // latest release, so suppress the "What's New" update popup for them.
        await _storageService.markWhatsNewSeen(kCurrentWhatsNewRelease.id);
      }
      await _handleResult(result);
    } catch (_) {
      if (!isClosed) emit(const AuthError('حدث خطأ غير متوقع، حاول مرة أخرى'));
    }
  }

  Future<void> verifyOtp(String otp) async {
    if (isClosed ||
        isBusy ||
        _phoneNumber == null ||
        needsProfile ||
        _needsOtpResend) {
      return;
    }
    if (!RegExp(r'^[0-9]{6}$').hasMatch(otp)) return;
    emit(const OtpVerifying());
    try {
      final result = await _verifyOtpUseCase.call(_phoneNumber!, otp);
      if (isClosed) return;
      switch (result) {
        case Success(data: final step):
          switch (step) {
            case OtpSession(user: final user):
              await _handleResult(Success(user));
            case OtpCompleteProfile(registrationToken: final token):
              _registrationToken = token;
              emit(const CompleteProfileRequired());
          }
        case Failure(
          message: final message,
          code: final code,
          retryAfterSeconds: final retryAfter,
        ):
          _needsOtpResend = const {
            'OTP_EXPIRED',
            'OTP_ALREADY_USED',
            'OTP_ATTEMPTS_EXCEEDED',
          }.contains(code);
          if (retryAfter != null && retryAfter >= 0 && retryAfter <= 86400) {
            _otpRetryAt = clock.now().add(Duration(seconds: retryAfter));
            _updateGlobalRetryAt(_otpRetryAt);
          }
          emit(
            OtpVerifyError(message, code: code, retryAfterSeconds: retryAfter),
          );
      }
    } catch (_) {
      if (!isClosed) {
        emit(const OtpVerifyError('تعذر التحقق من الرمز، حاول مرة أخرى'));
      }
    }
  }

  Future<void> requestOtp(String phoneNumber) async {
    if (isClosed || isBusy || needsProfile) return;
    phoneNumber = phoneNumber.trim();
    if (!AppRegex.phone.hasMatch(phoneNumber)) {
      emit(const AuthError('رقم الهاتف يجب أن يبدأ بـ 01 ويتكون من 11 رقم'));
      return;
    }
    _phoneNumber = phoneNumber;
    final now = clock.now();
    final activeDeadline = _effectiveGlobalRetryAt();
    if (activeDeadline != null && now.isBefore(activeDeadline)) {
      // Global cooldown active: a different number must still wait.
      _otpRetryAt = activeDeadline;
      emit(const OtpSent());
      return;
    }
    emit(const OtpSending());
    try {
      final result = await _requestOtp.call(phoneNumber);
      if (isClosed) return;
      switch (result) {
        case Success():
          _needsOtpResend = false;
          _otpRetryAt = clock.now().add(const Duration(minutes: 30));
          _updateGlobalRetryAt(_otpRetryAt);
          emit(const OtpSent());
        case Failure(
          message: final message,
          retryAfterSeconds: final retryAfter,
        ):
          if (retryAfter != null && retryAfter >= 0 && retryAfter <= 86400) {
            final delay = Duration(seconds: retryAfter);
            try {
              if (delay.inSeconds == retryAfter) {
                final serverDeadline = clock.now().add(delay);
                _otpRetryAt = serverDeadline;
                _updateGlobalRetryAt(
                  _latestDeadline(
                    clock.now().add(const Duration(minutes: 30)),
                    serverDeadline,
                  ),
                );
              }
            } on ArgumentError {
              // An invalid server deadline must not hide the original send error.
            }
          }
          emit(OtpSendError(message));
      }
    } catch (_) {
      if (!isClosed) {
        emit(
          const OtpSendError(
            'تعذر إرسال رمز التحقق، تحقق من اتصالك بالإنترنت وحاول مرة أخرى',
          ),
        );
      }
    }
  }

  Future<void> _handleResult(Result<AuthUser> result) async {
    switch (result) {
      case Success(data: final user):
        if (user.role != 'USER' &&
            user.role != 'CAPTAIN' &&
            user.role != 'STORE') {
          emit(const AuthError('تعذر تسجيل الدخول بهذا الرقم'));
          return;
        }
        await _tokenStorage.saveTokens(
          accessToken: user.token,
          refreshToken: user.refreshToken,
        );
        await _storageService.saveUserProfile(
          userId: user.userId,
          fullName: user.fullName,
          phoneNumber: user.phoneNumber,
          address: user.address,
          updateServiceArea: true,
          serviceAreaId: user.serviceAreaId,
          serviceAreaName: user.serviceAreaName,
          suggestedAreaName: user.suggestedAreaName,
          markSynced: true,
        );
        await _storageService.saveRoleMetadata(
          availableRoles: user.availableRoles,
          primaryRole: user.primaryRole,
          store: user.store,
          updateStore: true,
        );
        _registrationToken = null;
        _phoneNumber = null;
        if (isClosed) return;

        // Multi-role accounts (CAPTAIN + USER, or STORE + USER) choose how to enter.
        if (user.availableRoles.length > 1) {
          emit(RoleSelectionRequired(user));
          return;
        }

        await _completeSignInForRole(user, user.role);
      case Failure(message: final message):
        emit(AuthError(message));
    }
  }

  /// Finalizes login after the user selects a role on [RoleSelectionScreen].
  Future<void> selectInitialRole(AuthUser user, String chosenApiRole) async {
    if (isClosed) return;
    if (chosenApiRole == user.role) {
      await _completeSignInForRole(user, chosenApiRole);
      return;
    }
    final switched = await getIt<RoleSwitchService>().switchRole(
      chosenApiRole,
      navigate: false,
    );
    if (isClosed) return;
    switch (switched) {
      case Success():
        if (chosenApiRole == 'CAPTAIN') {
          emit(AuthenticatedAsDriver(user));
        } else if (chosenApiRole == 'STORE') {
          emit(AuthenticatedAsStore(user));
        } else {
          emit(AuthenticatedAsCustomer(user));
        }
      case Failure(message: final message):
        emit(AuthError(message));
        emit(RoleSelectionRequired(user));
    }
  }

  Future<void> _completeSignInForRole(AuthUser user, String activeApiRole) async {
    if (activeApiRole == 'CAPTAIN') {
      // Finish the fresh-login reset before the driver shell can read or
      // change availability. Restored sessions do not run this reset.
      final generation = _storageService.sessionGeneration;
      await getIt<UpdateStatusUseCase>().call(false);
      if (isClosed || !_storageService.isCurrentSession(generation)) return;
      await _storageService.setUserRole('driver');
      if (isClosed || !_storageService.isCurrentSession(generation)) return;
      unawaited(getIt<FcmService>().syncTokenWithBackend());
      emit(AuthenticatedAsDriver(user));
    } else if (activeApiRole == 'STORE') {
      await _storageService.setUserRole('store');
      if (isClosed) return;
      unawaited(getIt<FcmService>().syncTokenWithBackend());
      emit(AuthenticatedAsStore(user));
    } else {
      await _storageService.setUserRole('customer');
      if (isClosed) return;
      unawaited(getIt<FcmService>().syncTokenWithBackend());
      emit(AuthenticatedAsCustomer(user));
    }
  }

  /// Ends the shared session before resetting the login flow.
  Future<void> logout() async {
    await getIt<ApiClient>().logout();
    if (!isClosed) emit(const AuthInitial());
  }

  /// Keeps the longest active deadline so a shorter server Retry-After can
  /// never shrink the 15-minute global cooldown.
  DateTime? _latestDeadline(DateTime? current, DateTime? next) {
    if (current == null) return next;
    if (next == null) return current;
    return next.isAfter(current) ? next : current;
  }
}
