import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/models/store_summary.dart';
import '../../../../core/network/api_client.dart';
import '../../../../core/network/result.dart';
import '../../../../core/services/storage_service.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/account_section.dart';
import '../../../../core/widgets/app_loading_indicator.dart';
import '../../../../core/widgets/role_switch_card.dart';
import '../../data/datasources/store_remote_datasource.dart';

class StoreAccountScreen extends StatefulWidget {
  const StoreAccountScreen({super.key});

  @override
  State<StoreAccountScreen> createState() => _StoreAccountScreenState();
}

class _StoreAccountScreenState extends State<StoreAccountScreen> {
  StoreSummary? _store;
  bool _loading = false;
  bool _isLoggingOut = false;

  @override
  void initState() {
    super.initState();
    _store = getIt<StorageService>().getStoreSummary();
    _refreshStoreProfile();
  }

  Future<void> _refreshStoreProfile() async {
    setState(() => _loading = true);
    final res = await getIt<StoreRemoteDataSource>().getProfile();
    if (!mounted) return;
    if (res is Success<StoreSummary>) {
      await getIt<StorageService>().saveRoleMetadata(
        store: res.data,
        updateStore: true,
      );
      if (mounted) {
        setState(() {
          _store = res.data;
          _loading = false;
        });
      }
    } else {
      setState(() => _loading = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final storage = getIt<StorageService>();
    final phone = storage.getPhoneNumber() ?? '';
    final areaName = storage.getServiceAreaName() ?? storage.getServiceAreaId() ?? '—';
    final store = _store;

    return RefreshIndicator(
      onRefresh: _refreshStoreProfile,
      child: SingleChildScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 32),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const Text(
              'حساب المتجر',
              style: TextStyle(
                fontFamily: 'Cairo',
                fontSize: 20,
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            const SizedBox(height: 16),

            // Store header card (read-only open/closed status controlled by admin)
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppColors.primaryGlow,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(
                  color: AppColors.primary.withValues(alpha: 0.4),
                ),
              ),
              child: Row(
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: (store?.imgUrl != null && store!.imgUrl!.isNotEmpty)
                        ? CachedNetworkImage(
                            imageUrl: store.imgUrl!,
                            width: 60,
                            height: 60,
                            fit: BoxFit.cover,
                            errorWidget: (_, _, _) => _storeIcon(),
                          )
                        : _storeIcon(),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          store?.name ?? storage.getFullName() ?? 'متجري',
                          style: const TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                            color: AppColors.primaryDeep,
                          ),
                        ),
                        if (store != null) ...[
                          const SizedBox(height: 2),
                          Text(
                            store.categoryArabicLabel,
                            style: const TextStyle(
                              fontFamily: 'Cairo',
                              fontSize: 12.5,
                              color: AppColors.textSecondary,
                            ),
                          ),
                          const SizedBox(height: 6),
                          Row(
                            children: [
                              Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 3,
                                ),
                                decoration: BoxDecoration(
                                  color: store.isClosedNow || !store.isActive
                                      ? AppColors.error.withValues(alpha: 0.14)
                                      : Colors.green.withValues(alpha: 0.16),
                                  borderRadius: BorderRadius.circular(12),
                                ),
                                child: Text(
                                  !store.isActive
                                      ? 'المتجر معطّل من الإدارة'
                                      : store.isClosedNow
                                      ? 'مغلق الآن (تتحكم به الإدارة)'
                                      : 'مفتوح الآن',
                                  style: TextStyle(
                                    fontFamily: 'Cairo',
                                    fontSize: 11,
                                    fontWeight: FontWeight.bold,
                                    color: store.isClosedNow || !store.isActive
                                        ? AppColors.error
                                        : Colors.green.shade800,
                                  ),
                                ),
                              ),
                              if (_loading) ...[
                                const SizedBox(width: 8),
                                const SizedBox(
                                  width: 14,
                                  height: 14,
                                  child: AppLoadingIndicator(size: 14, strokeWidth: 2),
                                ),
                              ],
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),

            const SizedBox(height: 18),

            // Prominent switch-to-customer button on Store profile screen
            const RoleSwitchCard(currentApiRole: 'STORE'),

            const SizedBox(height: 22),

            AccountSection(
              title: 'بيانات الحساب',
              children: [
                AccountCard(
                  children: [
                    AccountTile(
                      icon: Icons.phone_android_rounded,
                      title: 'رقم الهاتف',
                      subtitle: phone,
                      subtitleTextDirection: TextDirection.ltr,
                    ),
                    AccountTile(
                      icon: Icons.location_city_outlined,
                      title: 'منطقة الخدمة',
                      subtitle: areaName,
                    ),
                    if (store?.openTime != null && store?.closeTime != null)
                      AccountTile(
                        icon: Icons.schedule_rounded,
                        title: 'مواعيد العمل',
                        subtitle: '${store!.openTime} - ${store.closeTime}',
                      ),
                  ],
                ),
              ],
            ),

            const SizedBox(height: 22),

            AccountSection(
              title: 'الحساب',
              children: [
                SizedBox(
                  width: double.infinity,
                  child: OutlinedButton.icon(
                    onPressed: _isLoggingOut
                        ? null
                        : () async {
                            setState(() => _isLoggingOut = true);
                            try {
                              await getIt<ApiClient>().logout();
                              if (context.mounted) {
                                context.go('/login');
                              }
                            } finally {
                              if (mounted) setState(() => _isLoggingOut = false);
                            }
                          },
                    style: OutlinedButton.styleFrom(
                      minimumSize: const Size(0, 52),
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
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _storeIcon() => Container(
    width: 60,
    height: 60,
    color: AppColors.primary,
    child: const Icon(
      Icons.storefront_rounded,
      size: 30,
      color: AppColors.primaryDeep,
    ),
  );
}
