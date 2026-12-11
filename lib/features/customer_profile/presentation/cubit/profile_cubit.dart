import 'package:injectable/injectable.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/result.dart';
import '../../../../core/profile/base_profile_cubit.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/services/user_profile_service.dart';
import '../../../auth/domain/usecases/delete_account_usecase.dart';
import '../../../customer_pricing/presentation/cubit/pricing_cubit.dart';
import 'profile_state.dart';

@injectable
class ProfileCubit extends BaseProfileCubit {
  final ApiClient _apiClient;
  final DeleteAccountUseCase _deleteAccountUseCase;

  ProfileCubit(
    StorageService storageService,
    this._apiClient,
    this._deleteAccountUseCase,
    UserProfileService profileService,
  ) : super(storageService, profileService);

  @override
  UserProfile? buildProfileFromStorage() {
    final name = storageService.getFullName();
    final phone = storageService.getPhoneNumber();
    if (name == null || phone == null) return null;
    return UserProfile(
      name: name,
      phone: phone,
      address: storageService.getAddress(),
      serviceAreaId: storageService.getServiceAreaId(),
      serviceAreaName: storageService.getServiceAreaName(),
      suggestedAreaName: storageService.getSuggestedAreaName(),
    );
  }

  Future<void> updateServiceArea(
    String serviceAreaId, {
    String? suggestedAreaName,
  }) => updateFields(
    serviceAreaId: serviceAreaId,
    suggestedAreaName: suggestedAreaName,
  );

  @override
  Future<void> onAfterProfileUpdated({String? serviceAreaId}) async {
    if (serviceAreaId != null && getIt.isRegistered<PricingCubit>()) {
      await getIt<PricingCubit>().load(force: true);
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
