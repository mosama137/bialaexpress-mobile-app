import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/network/result.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/edit_name_dialog.dart';
import '../../../customer_profile/presentation/cubit/profile_state.dart';
import '../cubit/driver_profile_cubit.dart';

class DriverProfileScreen extends StatefulWidget {
  const DriverProfileScreen({super.key});

  @override
  State<DriverProfileScreen> createState() => _DriverProfileScreenState();
}

class _DriverProfileScreenState extends State<DriverProfileScreen> {
  bool _isLoggingOut = false;
  bool _isDeleting = false;

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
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
          Expanded(
            child: BlocListener<DriverProfileCubit, ProfileState>(
              listener: (context, state) {
                if (state is ProfileNameUpdateError) {
                  AppSnackbar.error(context, state.message);
                }
              },
              child: BlocBuilder<DriverProfileCubit, ProfileState>(
                builder: (context, state) {
                  if (state is ProfileInitial) {
                    context.read<DriverProfileCubit>().loadProfile();
                    return const Center(child: AppLoadingIndicator());
                  }

                  if (state is ProfileLoading) {
                    return const Center(child: AppLoadingIndicator());
                  }

                  if (state is ProfileLoaded ||
                      state is ProfileNameUpdateError) {
                    final profile = state is ProfileLoaded
                        ? state.profile
                        : (state as ProfileNameUpdateError).profile;
                    return SingleChildScrollView(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 24.0,
                        vertical: 20.0,
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          const SizedBox(height: 10),

                          Row(
                            crossAxisAlignment: CrossAxisAlignment.center,
                            children: [
                              Expanded(
                                child: _buildInfoCard(
                                  label: 'الاسم كامل',
                                  value: profile.name,
                                  icon: Icons.person_outline_rounded,
                                ),
                              ),
                              IconButton(
                                tooltip: 'تعديل الاسم',
                                icon: const Icon(
                                  Icons.edit_outlined,
                                  color: AppColors.primaryDark,
                                ),
                                onPressed: () =>
                                    _showEditNameDialog(context, profile.name),
                              ),
                            ],
                          ),
                          const SizedBox(height: 14),
                          _buildInfoCard(
                            label: 'رقم الهاتف',
                            value: profile.phone,
                            icon: Icons.phone_android_rounded,
                          ),

                          const SizedBox(height: 24),

                          TextButton.icon(
                            onPressed: () async {
                              final cubit = context.read<DriverProfileCubit>();
                              final address = await showEditNameDialog(
                                context,
                                profile.address ?? '',
                                isAddress: true,
                              );
                              if (address != null && !cubit.isClosed) {
                                await cubit.updateAddress(address);
                              }
                            },
                            icon: const Icon(
                              Icons.location_on_outlined,
                              color: AppColors.primaryDark,
                              size: 18,
                            ),
                            label: Text(
                              'العنوان: ${profile.address ?? 'إضافة عنوان'}',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppColors.primaryDark,
                              ),
                            ),
                          ),

                          const SizedBox(height: 16),

                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: OutlinedButton.icon(
                              onPressed: _isLoggingOut
                                  ? null
                                  : () async {
                                      setState(() => _isLoggingOut = true);
                                      try {
                                        await context
                                            .read<DriverProfileCubit>()
                                            .logout();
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
                                side: const BorderSide(
                                  color: AppColors.error,
                                  width: 1.2,
                                ),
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
                              label: _isLoggingOut
                                  ? const Text(
                                      'جارٍ تسجيل الخروج...',
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    )
                                  : const Text(
                                      'تسجيل الخروج',
                                      style: TextStyle(
                                        fontFamily: 'Cairo',
                                        fontSize: 15,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                            ),
                          ),

                          const SizedBox(height: 12),

                          SizedBox(
                            width: double.infinity,
                            height: 52,
                            child: ElevatedButton.icon(
                              onPressed: _isDeleting
                                  ? null
                                  : () => _confirmDeleteAccount(context),
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.error,
                                foregroundColor: AppColors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: _isDeleting
                                  ? const SizedBox(
                                      width: 20,
                                      height: 20,
                                      child: AppLoadingIndicator(
                                        color: AppColors.white,
                                        size: 20,
                                        strokeWidth: 2,
                                      ),
                                    )
                                  : const Icon(
                                      Icons.delete_forever_rounded,
                                      size: 18,
                                    ),
                              label: Text(
                                _isDeleting ? 'جارٍ الحذف...' : 'حذف الحساب',
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 15,
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  if (state is ProfileError) {
                    return Center(
                      child: Text(
                        state.message,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          color: AppColors.error,
                        ),
                      ),
                    );
                  }

                  return const SizedBox.shrink();
                },
              ),
            ),
          ),
        ],
      ),
    );
  }

  Future<void> _confirmDeleteAccount(BuildContext context) async {
    final confirmed = await AppDialog.confirm(
      context,
      title: 'حذف الحساب',
      message:
          'سيتم حذف حسابك وكل بياناتك نهائيًا ولا يمكن التراجع عن هذا الإجراء. هل أنت متأكد؟',
      primaryLabel: 'حذف نهائي',
      secondaryLabel: 'إلغاء',
      isDestructive: true,
    );
    if (confirmed != true || !context.mounted) return;

    setState(() => _isDeleting = true);
    try {
      final cubit = context.read<DriverProfileCubit>();
      final result = await cubit.deleteAccount();
      if (!context.mounted) return;

      switch (result) {
        case Success():
          AppSnackbar.success(context, 'تم حذف الحساب بنجاح');
          context.go('/login');
        case Failure(message: final message):
          AppSnackbar.error(context, message);
      }
    } finally {
      if (mounted) setState(() => _isDeleting = false);
    }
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

  Widget _buildInfoCard({
    required String label,
    required String value,
    required IconData icon,
  }) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16.0),
      decoration: BoxDecoration(
        color: AppColors.white,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            padding: const EdgeInsets.all(10),
            decoration: BoxDecoration(
              color: AppColors.background,
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppColors.primaryDark, size: 20),
          ),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  label,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 11,
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 3),
                Text(
                  value,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 14,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
