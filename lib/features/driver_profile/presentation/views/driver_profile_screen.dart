import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/services/app_rating_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/account_header.dart';
import '../../../../core/widgets/account_section.dart';
import '../../../../core/widgets/account_skeleton.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_rating_dialog.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/edit_name_dialog.dart';
import '../../../../core/widgets/role_switch_card.dart';
import '../../../customer_profile/presentation/cubit/profile_state.dart';
import '../cubit/driver_profile_cubit.dart';

class DriverProfileScreen extends StatefulWidget {
  const DriverProfileScreen({super.key});

  @override
  State<DriverProfileScreen> createState() => _DriverProfileScreenState();
}

class _DriverProfileScreenState extends State<DriverProfileScreen> {
  bool _isLoggingOut = false;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: SingleChildScrollView(
        child: Column(
          children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  'الحساب الشخصي',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
            ),
            BlocListener<DriverProfileCubit, ProfileState>(
              listener: (context, state) {
                if (state is ProfileNameUpdateError) {
                  AppSnackbar.error(context, state.message);
                }
              },
              child: BlocBuilder<DriverProfileCubit, ProfileState>(
                builder: (context, state) {
                  if (state is ProfileInitial) {
                    context.read<DriverProfileCubit>().loadProfile();
                    return const AccountSkeleton(
                      sectionCount: 2,
                      actionCount: 1,
                    );
                  }

                  if (state is ProfileLoading) {
                    return const AccountSkeleton(
                      sectionCount: 2,
                      actionCount: 1,
                    );
                  }

                  if (state is ProfileLoaded ||
                      state is ProfileNameUpdateError) {
                    final profile = state is ProfileLoaded
                        ? state.profile
                        : (state as ProfileNameUpdateError).profile;
                    final isRated = getIt<AppRatingService>().isRated;

                    return Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AccountHeader(
                            name: profile.name,
                            phone: profile.phone,
                          ),
                          const SizedBox(height: 18),
                          const RoleSwitchCard(currentApiRole: 'CAPTAIN'),
                          const SizedBox(height: 22),
                          AccountSection(
                            title: 'بياناتي',
                            children: [
                              AccountCard(
                                children: [
                                  AccountTile(
                                    icon: Icons.person_outline_rounded,
                                    title: 'الاسم',
                                    subtitle: profile.name,
                                    onTap: () => _showEditNameDialog(
                                      context,
                                      profile.name,
                                    ),
                                  ),
                                  AccountTile(
                                    icon: Icons.phone_android_rounded,
                                    title: 'رقم الهاتف',
                                    subtitle: profile.phone,
                                    subtitleTextDirection: TextDirection.ltr,
                                  ),
                                  AccountTile(
                                    icon: Icons.location_on_outlined,
                                    title: 'العنوان',
                                    subtitle: profile.address ?? 'إضافة عنوان',
                                    onTap: () => _editAddress(context, profile),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 22),
                          AccountSection(
                            title: 'التطبيق',
                            children: [
                              AccountCard(
                                children: [
                                  AccountTile(
                                    icon: Icons.star_outline_rounded,
                                    title: 'قيّم التطبيق',
                                    subtitle: isRated
                                        ? 'شكراً لتقييمك'
                                        : 'رأيك يساعدنا نطوّر الخدمة',
                                    onTap: () async {
                                      await showAppRatingDialog(
                                        context,
                                        isCustomer: false,
                                      );
                                      if (mounted) setState(() {});
                                    },
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 22),
                          AccountSection(
                            title: 'الحساب',
                            children: [_buildLogoutButton(context)],
                          ),
                        ],
                      ),
                    );
                  }

                  if (state is ProfileError) {
                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: Center(
                        child: Text(
                          state.message,
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            color: AppColors.error,
                          ),
                        ),
                      ),
                    );
                  }

                  return const SizedBox.shrink();
                },
              ),
            ),
          ],
        ),
      ),
    );
  }

  Future<void> _editAddress(BuildContext context, UserProfile profile) async {
    final cubit = context.read<DriverProfileCubit>();
    final address = await showEditNameDialog(
      context,
      profile.address ?? '',
      isAddress: true,
    );
    if (address != null && !cubit.isClosed) {
      await cubit.updateAddress(address);
    }
  }

  Widget _buildLogoutButton(BuildContext context) {
    return ConstrainedBox(
      constraints: const BoxConstraints(
        minWidth: double.infinity,
        minHeight: 52,
      ),
      child: OutlinedButton.icon(
        onPressed: _isLoggingOut
            ? null
            : () async {
                setState(() => _isLoggingOut = true);
                try {
                  await context.read<DriverProfileCubit>().logout();
                  if (context.mounted) {
                    context.go('/login');
                  }
                } finally {
                  if (mounted) {
                    setState(() => _isLoggingOut = false);
                  }
                }
              },
        style: OutlinedButton.styleFrom(
          foregroundColor: AppColors.error,
          side: const BorderSide(color: AppColors.error, width: 1.2),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        icon: _isLoggingOut
            ? const SizedBox(
                width: 20,
                height: 20,
                child: AppLoadingIndicator(
                  color: AppColors.error,
                  size: 20,
                  strokeWidth: 2,
                ),
              )
            : const Icon(Icons.logout_rounded, size: 18),
        label: Text(
          _isLoggingOut ? 'جارٍ تسجيل الخروج...' : 'تسجيل الخروج',
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    );
  }

  Future<void> _showEditNameDialog(
    BuildContext context,
    String currentName,
  ) async {
    final cubit = context.read<DriverProfileCubit>();
    final result = await showEditNameDialog(context, currentName);
    if (result == null ||
        result.isEmpty ||
        result == currentName ||
        !context.mounted) {
      return;
    }
    await cubit.updateName(result);
    if (!context.mounted) return;
    if (cubit.state is ProfileLoaded) {
      AppSnackbar.success(context, 'تم تحديث الاسم بنجاح');
    }
  }
}
