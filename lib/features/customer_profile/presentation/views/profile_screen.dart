import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/tour/app_tour_mixin.dart';
import '../../../../core/tour/app_tour_step.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/edit_name_dialog.dart';
import '../../../../core/widgets/customer_service_card.dart';
import '../../../../core/widgets/shimmer.dart';
import '../../../../core/network/result.dart';
import '../cubit/profile_cubit.dart';
import '../cubit/profile_state.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with AppTourMixin, MinimumLoadingDelay {
  // Instance fields, not module-level: a module-level GlobalKey is shared by
  // every ProfileScreen that ever exists, which crashes with "Duplicate
  // GlobalKey" the moment two instances are briefly alive at once (a route
  // transition, or this screen pushed twice) — each instance now owns its
  // own keys.
  final _editNameButtonKey = GlobalKey();
  final _customerServiceCardKey = GlobalKey();

  bool _tourStarted = false;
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
            BlocListener<ProfileCubit, ProfileState>(
              listener: (context, state) {
                if (state is ProfileNameUpdateError) {
                  AppSnackbar.error(context, state.message);
                }
              },
              child: BlocBuilder<ProfileCubit, ProfileState>(
                builder: (context, state) {
                  setTourAvailable(
                    minimumDelayElapsed &&
                        (state is ProfileLoaded ||
                            state is ProfileNameUpdateError),
                  );
                  if (state is ProfileInitial) {
                    context.read<ProfileCubit>().loadProfile();
                  }

                  if (state is ProfileInitial ||
                      state is ProfileLoading ||
                      !minimumDelayElapsed) {
                    return const _ProfileSkeleton();
                  }

                  if (state is ProfileLoaded ||
                      state is ProfileNameUpdateError) {
                    final profile = state is ProfileLoaded
                        ? state.profile
                        : (state as ProfileNameUpdateError).profile;

                    // Deferred until real data is loaded, rather than
                    // initState — a first-ever visit lands on the loading
                    // state above, where the target widgets don't exist yet.
                    if (!_tourStarted) {
                      _tourStarted = true;
                      startTourOnce(
                        tourId: 'profile_screen_tour',
                        steps: () => [
                          AppTourStep(
                            targetKey: _customerServiceCardKey,
                            title: 'خدمة العملاء',
                            description:
                                'تقدر تتواصل مع خدمة العملاء بالاتصال أو عبر واتساب من هنا.',
                            // This card sits right before the logout/delete
                            // buttons, with nothing to scroll into that
                            // would open up real room below it — the
                            // auto-picker's "more room above" reading is
                            // technically correct but means climbing back
                            // up over the card itself. Forced below instead
                            // so the card always stays fully visible.
                            preferBelow: true,
                          ),
                          AppTourStep(
                            targetKey: _editNameButtonKey,
                            title: 'تعديل الاسم',
                            description: 'اضغط هنا لو عايز تغيّر اسمك.',
                          ),
                        ],
                      );
                    }

                    return Padding(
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
                                key: _editNameButtonKey,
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
                            textDirection: TextDirection.ltr,
                          ),
                          const SizedBox(height: 14),
                          KeyedSubtree(
                            key: _customerServiceCardKey,
                            child: const CustomerServiceCard(),
                          ),

                          const SizedBox(height: 24),

                          TextButton.icon(
                            onPressed: () async {
                              final cubit = context.read<ProfileCubit>();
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
                            child: OutlinedButton.icon(
                              onPressed: _isLoggingOut
                                  ? null
                                  : () async {
                                      setState(() => _isLoggingOut = true);
                                      try {
                                        await context
                                            .read<ProfileCubit>()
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
                                minimumSize: const Size(0, 52),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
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
                              label: Text(
                                _isLoggingOut
                                    ? 'جارٍ تسجيل الخروج...'
                                    : 'تسجيل الخروج',
                                style: const TextStyle(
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
                            child: ElevatedButton.icon(
                              onPressed: () => _confirmDeleteAccount(context),
                              style: ElevatedButton.styleFrom(
                                minimumSize: const Size(0, 52),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 12,
                                ),
                                backgroundColor: AppColors.error,
                                foregroundColor: AppColors.white,
                                shape: RoundedRectangleBorder(
                                  borderRadius: BorderRadius.circular(12),
                                ),
                              ),
                              icon: const Icon(
                                Icons.delete_forever_rounded,
                                size: 18,
                              ),
                              label: const Text(
                                'حذف الحساب',
                                style: TextStyle(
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
                    return Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        state.message,
                        textAlign: TextAlign.center,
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
          ],
        ),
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

    final cubit = context.read<ProfileCubit>();
    final result = await cubit.deleteAccount();
    if (!context.mounted) return;

    switch (result) {
      case Success():
        AppSnackbar.success(context, 'تم حذف الحساب بنجاح');
        context.go('/login');
      case Failure(message: final message):
        AppSnackbar.error(context, message);
    }
  }

  Future<void> _showEditNameDialog(
    BuildContext context,
    String currentName,
  ) async {
    final cubit = context.read<ProfileCubit>();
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
    TextDirection? textDirection,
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
                  textDirection: textDirection,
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

/// Mirrors the loaded profile layout's shape: name field + edit button row,
/// phone field, customer-service card, then the three action buttons.
class _ProfileSkeleton extends StatelessWidget {
  const _ProfileSkeleton();

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24.0, vertical: 20.0),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Row(
              children: [
                const Expanded(child: ShimmerBox(height: 66, borderRadius: 12)),
                const SizedBox(width: 8),
                const ShimmerBox(width: 40, height: 40, borderRadius: 20),
              ],
            ),
            const SizedBox(height: 14),
            const ShimmerBox(height: 66, borderRadius: 12),
            const SizedBox(height: 14),
            const ShimmerBox(height: 72, borderRadius: 16),
            const SizedBox(height: 24),
            const ShimmerBox(width: 160, height: 16, borderRadius: 4),
            const SizedBox(height: 16),
            const ShimmerBox(height: 52, borderRadius: 12),
            const SizedBox(height: 12),
            const ShimmerBox(height: 52, borderRadius: 12),
          ],
        ),
      ),
    );
  }
}
