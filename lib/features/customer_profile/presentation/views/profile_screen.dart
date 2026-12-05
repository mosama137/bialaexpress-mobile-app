import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/network/api_endpoints.dart';
import '../../../../core/network/result.dart';
import '../../../../core/services/app_rating_service.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/tour/app_tour_mixin.dart';
import '../../../../core/tour/app_tour_step.dart';
import '../../../../core/utils/in_app_browser.dart';
import '../../../../core/widgets/account_header.dart';
import '../../../../core/widgets/account_section.dart';
import '../../../../core/widgets/account_skeleton.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/app_rating_dialog.dart';
import '../../../../core/widgets/app_snackbar.dart';
import '../../../../core/widgets/customer_service_card.dart';
import '../../../../core/widgets/edit_name_dialog.dart';
import '../../../../core/widgets/role_switch_card.dart';
import '../../../../core/widgets/service_area_picker.dart';
import '../../../../core/widgets/shimmer.dart';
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
  final _profileInfoKey = GlobalKey();
  final _customerServiceCardKey = GlobalKey();
  final _ratingTileKey = GlobalKey();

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
                    return const AccountSkeleton(
                      sectionCount: 3,
                      actionCount: 2,
                    );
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
                            targetKey: _profileInfoKey,
                            title: 'بياناتك ومنطقتك وعنوانك',
                            description:
                                'من هنا تقدر تعدل اسمك ومنطقة الخدمة وعنوان التوصيل المسجل لاستخدامهم تلقائياً في طلباتك.',
                          ),
                          AppTourStep(
                            targetKey: _customerServiceCardKey,
                            title: 'خدمة العملاء',
                            description:
                                'تقدر تتواصل مع الدعم الفني وخدمة العملاء بالاتصال أو عبر واتساب مباشرة.',
                            // This card sits before the account actions,
                            // with nothing below that opens real room — the
                            // auto-picker's "more room above" reading means
                            // climbing back over the card itself. Force
                            // below so it always stays fully visible.
                            preferBelow: true,
                          ),
                          AppTourStep(
                            targetKey: _ratingTileKey,
                            title: 'قيّم التطبيق',
                            description:
                                'شاركنا رأيك وتجربتك لمساعدتنا في تطوير الخدمة دائماً.',
                          ),
                        ],
                      );
                    }

                    final isRated = getIt<AppRatingService>().isRated;
                    final storage = getIt<StorageService>();

                    return Padding(
                      padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          AccountHeader(
                            name: profile.name,
                            phone: profile.phone,
                          ),
                          const RoleSwitchCard(
                            currentApiRole: 'USER',
                            margin: EdgeInsets.only(top: 18),
                          ),
                          const SizedBox(height: 22),
                          AccountSection(
                            title: 'بياناتي',
                            children: [
                              AccountCard(
                                key: _profileInfoKey,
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
                                    icon: Icons.location_city_outlined,
                                    title: 'منطقة الخدمة',
                                    subtitle: profile.displayAreaLabel,
                                    onTap: () async {
                                      final picked =
                                          await showServiceAreaPickerDialog(
                                            context,
                                            initialAreaId: profile.serviceAreaId,
                                            initialSuggestedName:
                                                profile.suggestedAreaName,
                                          );
                                      if (picked != null && context.mounted) {
                                        await context
                                            .read<ProfileCubit>()
                                            .updateServiceArea(
                                              picked.serviceAreaId,
                                              suggestedAreaName:
                                                  picked.suggestedAreaName,
                                            );
                                      }
                                    },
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
                            title: 'الدعم',
                            children: [
                              KeyedSubtree(
                                key: _customerServiceCardKey,
                                child: const CustomerServiceCard(),
                              ),
                              AccountCard(
                                children: [
                                  KeyedSubtree(
                                    key: _ratingTileKey,
                                    child: AccountTile(
                                      icon: Icons.star_outline_rounded,
                                      title: 'قيّم التطبيق',
                                      subtitle: isRated
                                          ? 'شكراً لتقييمك'
                                          : 'رأيك يساعدنا نطوّر الخدمة',
                                      onTap: () async {
                                        await showAppRatingDialog(
                                          context,
                                          isCustomer: true,
                                        );
                                        if (mounted) setState(() {});
                                      },
                                    ),
                                  ),
                                  AccountTile(
                                    icon: Icons.facebook,
                                    title: 'تابعنا على صفحتنا',
                                    subtitle:
                                        'تابعنا لتلقي أحدث العروض والخصومات',
                                    onTap: () async {
                                      final opened = await launchUrl(
                                        Uri.parse(
                                          'https://www.facebook.com/bialaexpress',
                                        ),
                                        mode: LaunchMode.externalApplication,
                                      );
                                      if (!opened && context.mounted) {
                                        AppSnackbar.error(
                                          context,
                                          'تعذر فتح صفحة فيسبوك',
                                        );
                                      }
                                    },
                                  ),
                                  AccountTile(
                                    icon: Icons.privacy_tip_outlined,
                                    title: 'سياسة الخصوصية',
                                    onTap: () => openInAppUrl(
                                      context,
                                      ApiConfig.privacyPolicyUrl,
                                      errorMessage:
                                          'تعذر فتح سياسة الخصوصية، حاول مرة أخرى',
                                    ),
                                  ),
                                ],
                              ),
                            ],
                          ),
                          const SizedBox(height: 22),
                          AccountSection(
                            title: 'الحساب',
                            children: [
                              ListenableBuilder(
                                listenable: storage,
                                builder: (context, _) {
                                  final primaryRole = storage.getPrimaryRole();
                                  final canSelfDelete =
                                      !storage.canSwitchRole &&
                                      (primaryRole == null ||
                                          primaryRole == 'USER');
                                  if (!canSelfDelete) {
                                    return const SizedBox.shrink();
                                  }
                                  return _buildDeleteButton(context);
                                },
                              ),
                              _buildLogoutButton(context),
                            ],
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

  Future<void> _editAddress(BuildContext context, UserProfile profile) async {
    final cubit = context.read<ProfileCubit>();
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
    return SizedBox(
      width: double.infinity,
      child: OutlinedButton.icon(
        onPressed: _isLoggingOut
            ? null
            : () async {
                setState(() => _isLoggingOut = true);
                try {
                  await context.read<ProfileCubit>().logout();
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
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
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

  Widget _buildDeleteButton(BuildContext context) {
    return SizedBox(
      width: double.infinity,
      child: ElevatedButton.icon(
        onPressed: () => _confirmDeleteAccount(context),
        style: ElevatedButton.styleFrom(
          minimumSize: const Size(0, 52),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          backgroundColor: AppColors.error,
          foregroundColor: AppColors.white,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        icon: const Icon(Icons.delete_forever_rounded, size: 18),
        label: const Text(
          'حذف الحساب',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 15,
            fontWeight: FontWeight.bold,
          ),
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
}
