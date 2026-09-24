import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/network/result.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/services/user_profile_service.dart';
import '../../../auth/domain/usecases/delete_account_usecase.dart';
import '../../../customer_profile/presentation/cubit/profile_state.dart';
import '../../../driver_home/domain/usecases/update_status_usecase.dart';

/// Captain-side twin of `ProfileCubit`; reuses the same `ProfileState` shape.
@injectable
class DriverProfileCubit extends Cubit<ProfileState> {
  final StorageService _storageService;
  final ApiClient _apiClient;
  final UpdateStatusUseCase _updateStatusUseCase;
  final DeleteAccountUseCase _deleteAccountUseCase;
  final UserProfileService _profileService;

  DriverProfileCubit(
    this._storageService,
    this._apiClient,
    this._updateStatusUseCase,
    this._deleteAccountUseCase,
    this._profileService,
  ) : super(ProfileInitial());

  /// Loads the real logged-in captain's name/phone, persisted at login.
  Future<void> loadProfile() async {
    emit(ProfileLoading());

    final name = _storageService.getFullName();
    final phone = _storageService.getPhoneNumber();
    if (name == null || phone == null) {
      emit(const ProfileError('تعذر تحميل بيانات الحساب'));
      return;
    }

    emit(
      ProfileLoaded(
        profile: UserProfile(
          name: name,
          phone: phone,
          address: _storageService.getAddress(),
        ),
      ),
    );
    if (await _profileService.refresh() && !isClosed) {
      emit(
        ProfileLoaded(
          profile: UserProfile(
            name: _storageService.getFullName()!,
            phone: _storageService.getPhoneNumber()!,
            address: _storageService.getAddress(),
          ),
        ),
      );
    }
  }

  /// Updates the logged-in captain's full name via the backend, persists it
  /// locally, and reflects it in state. Mirrors `ProfileCubit.updateName`.
  Future<void> updateName(String fullName) => _update(fullName: fullName);
  Future<void> updateAddress(String address) => _update(address: address);

  Future<void> _update({String? fullName, String? address}) async {
    final current = state;
    final UserProfile currentProfile;
    if (current is ProfileLoaded) {
      currentProfile = current.profile;
    } else if (current is ProfileNameUpdateError) {
      currentProfile = current.profile;
    } else {
      return;
    }
    if (fullName != null &&
        (fullName.trim().isEmpty || fullName.trim().length > 50)) {
      emit(ProfileNameUpdateError('أدخل الاسم (حتى 50 حرفاً)', currentProfile));
      return;
    }
    if (address != null &&
        (address.trim().isEmpty || address.trim().length > 50)) {
      emit(
        ProfileNameUpdateError('أدخل العنوان (حتى 50 حرفاً)', currentProfile),
      );
      return;
    }
    try {
      if (!await _profileService.update(fullName: fullName, address: address) ||
          isClosed) {
        return;
      }
      emit(
        ProfileLoaded(
          profile: UserProfile(
            name: _storageService.getFullName()!,
            phone: _storageService.getPhoneNumber()!,
            address: _storageService.getAddress(),
          ),
        ),
      );
    } on DioException catch (e) {
      final message = e.response?.data is Map
          ? e.response?.data['message'] as String?
          : null;
      if (!isClosed) {
        emit(
          ProfileNameUpdateError(
            message ?? 'تعذر تحديث بيانات الحساب',
            currentProfile,
          ),
        );
      }
    } catch (_) {
      if (!isClosed) {
        emit(
          ProfileNameUpdateError('تعذر تحديث بيانات الحساب', currentProfile),
        );
      }
    }
  }

  /// Clears the captain session on logout, including any cached active order —
  /// otherwise the next captain to sign in on this device inherits it.
  Future<void> logout() async {
    // No ProfileLoading emit here on purpose: the screen shows an in-button
    // AppLoadingIndicator and must stay on ProfileLoaded during logout.
    await _apiClient.logout();
    if (!isClosed) emit(ProfileInitial());
  }

  /// Permanently deletes the account. On success, clears the local session
  /// exactly like [logout] so the caller can safely navigate to /login.
  Future<Result<void>> deleteAccount() async {
    // Must run before the account is deleted below — otherwise the captain
    // stays flagged online/available on the admin dashboard after deletion.
    try {
      await _updateStatusUseCase.call(false);
    } catch (e) {
      if (kDebugMode) debugPrint('[driver-profile] status→offline failed: $e');
    }
    final result = await _deleteAccountUseCase();
    if (result is Success) {
      await _apiClient.logout(notifyServer: false);
      if (!isClosed) emit(ProfileInitial());
    }
    return result;
  }
}
