import 'package:dio/dio.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:injectable/injectable.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/result.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/services/user_profile_service.dart';
import '../../../auth/domain/usecases/delete_account_usecase.dart';
import '../../../customer_pricing/presentation/cubit/pricing_cubit.dart';
import 'profile_state.dart';

@injectable
class ProfileCubit extends Cubit<ProfileState> {
  final StorageService _storageService;
  final ApiClient _apiClient;
  final DeleteAccountUseCase _deleteAccountUseCase;
  final UserProfileService _profileService;

  ProfileCubit(
    this._storageService,
    this._apiClient,
    this._deleteAccountUseCase,
    this._profileService,
  ) : super(ProfileInitial());

  UserProfile _buildProfile() => UserProfile(
    name: _storageService.getFullName()!,
    phone: _storageService.getPhoneNumber()!,
    address: _storageService.getAddress(),
    serviceAreaId: _storageService.getServiceAreaId(),
    serviceAreaName: _storageService.getServiceAreaName(),
    suggestedAreaName: _storageService.getSuggestedAreaName(),
  );

  /// Loads the real logged-in user's name/phone, persisted at login.
  Future<void> loadProfile() async {
    emit(ProfileLoading());

    final name = _storageService.getFullName();
    final phone = _storageService.getPhoneNumber();
    if (name == null || phone == null) {
      emit(const ProfileError('تعذر تحميل بيانات الحساب'));
      return;
    }

    emit(ProfileLoaded(profile: _buildProfile()));
    if (await _profileService.refresh() && !isClosed) {
      emit(ProfileLoaded(profile: _buildProfile()));
    }
  }

  /// Updates the logged-in user's full name via the backend, persists it
  /// locally, and reflects it in state. Leaves state unchanged (aside from
  /// a transient error state) on failure.
  Future<void> updateName(String fullName) => _update(fullName: fullName);
  Future<void> updateAddress(String address) => _update(address: address);
  Future<void> updateServiceArea(
    String serviceAreaId, {
    String? suggestedAreaName,
  }) => _update(
    serviceAreaId: serviceAreaId,
    suggestedAreaName: suggestedAreaName,
  );

  Future<void> _update({
    String? fullName,
    String? address,
    String? serviceAreaId,
    String? suggestedAreaName,
  }) async {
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
      if (!await _profileService.update(
            fullName: fullName,
            address: address,
            serviceAreaId: serviceAreaId,
            suggestedAreaName: suggestedAreaName,
          ) ||
          isClosed) {
        return;
      }
      if (serviceAreaId != null && getIt.isRegistered<PricingCubit>()) {
        await getIt<PricingCubit>().load(force: true);
      }
      if (!isClosed) emit(ProfileLoaded(profile: _buildProfile()));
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

  /// Clears the user session on logout.
  Future<void> logout() async {
    if (getIt.isRegistered<PricingCubit>()) {
      getIt<PricingCubit>().reset();
    }
    await _apiClient.logout();
    if (!isClosed) emit(ProfileInitial());
  }

  /// Permanently deletes the account. On success, clears the local session
  /// exactly like [logout] so the caller can safely navigate to /login.
  Future<Result<void>> deleteAccount() async {
    final result = await _deleteAccountUseCase();
    if (result is Success) {
      if (getIt.isRegistered<PricingCubit>()) {
        getIt<PricingCubit>().reset();
      }
      await _apiClient.logout(notifyServer: false);
      if (!isClosed) emit(ProfileInitial());
    }
    return result;
  }
}
