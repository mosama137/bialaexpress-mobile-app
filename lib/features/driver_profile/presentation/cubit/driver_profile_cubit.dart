import 'package:injectable/injectable.dart';

import '../../../../core/network/api_client.dart';
import '../../../../core/profile/base_profile_cubit.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/services/user_profile_service.dart';
import '../../../customer_profile/presentation/cubit/profile_state.dart';

/// Captain-side twin of `ProfileCubit`; inherits shared load/update logic from
/// [BaseProfileCubit] and reuses `ProfileState`.
@injectable
class DriverProfileCubit extends BaseProfileCubit {
  final ApiClient _apiClient;

  DriverProfileCubit(
    StorageService storageService,
    this._apiClient,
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
    );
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
