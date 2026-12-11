import 'package:flutter_bloc/flutter_bloc.dart';

import '../../features/customer_profile/presentation/cubit/profile_state.dart';
import '../network/map_dio_error.dart';
import '../services/storage_service.dart';
import '../services/user_profile_service.dart';

/// Shared profile load/refresh/validation/update logic inherited by both
/// [ProfileCubit] (customer) and [DriverProfileCubit] (captain).
abstract class BaseProfileCubit extends Cubit<ProfileState> {
  final StorageService storageService;
  final UserProfileService profileService;

  BaseProfileCubit(this.storageService, this.profileService)
      : super(ProfileInitial());

  /// Subclasses can customize which profile fields are populated from storage.
  UserProfile? buildProfileFromStorage();

  /// Hook run after a successful profile update (e.g. refreshing area pricing).
  Future<void> onAfterProfileUpdated({String? serviceAreaId}) async {}

  Future<void> loadProfile() async {
    emit(ProfileLoading());

    final initialProfile = buildProfileFromStorage();
    if (initialProfile == null) {
      emit(const ProfileError('تعذر تحميل بيانات الحساب'));
      return;
    }

    emit(ProfileLoaded(profile: initialProfile));
    if (await profileService.refresh() && !isClosed) {
      final refreshedProfile = buildProfileFromStorage();
      if (refreshedProfile != null) {
        emit(ProfileLoaded(profile: refreshedProfile));
      }
    }
  }

  Future<void> updateName(String fullName) => updateFields(fullName: fullName);
  Future<void> updateAddress(String address) => updateFields(address: address);

  Future<void> updateFields({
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
        (address.trim().isEmpty || address.trim().length > 255)) {
      emit(
        ProfileNameUpdateError('أدخل العنوان (حتى 255 حرفاً)', currentProfile),
      );
      return;
    }
    try {
      if (!await profileService.update(
            fullName: fullName,
            address: address,
            serviceAreaId: serviceAreaId,
            suggestedAreaName: suggestedAreaName,
          ) ||
          isClosed) {
        return;
      }
      await onAfterProfileUpdated(serviceAreaId: serviceAreaId);
      if (!isClosed) {
        final updatedProfile = buildProfileFromStorage();
        if (updatedProfile != null) {
          emit(ProfileLoaded(profile: updatedProfile));
        }
      }
    } catch (e) {
      if (!isClosed) {
        emit(
          ProfileNameUpdateError(
            mapDioError(e, fallbackMessage: 'تعذر تحديث بيانات الحساب'),
            currentProfile,
          ),
        );
      }
    }
  }
}
