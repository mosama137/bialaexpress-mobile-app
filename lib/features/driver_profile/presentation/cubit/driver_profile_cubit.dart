import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/services/user_profile_service.dart';
import '../../../customer_profile/presentation/cubit/profile_state.dart';

/// Captain-side twin of `ProfileCubit`; reuses the same `ProfileState` shape.
@injectable
class DriverProfileCubit extends Cubit<ProfileState> {
  final StorageService _storageService;
  final ApiClient _apiClient;
  final UserProfileService _profileService;

  DriverProfileCubit(
    this._storageService,
    this._apiClient,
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
}
