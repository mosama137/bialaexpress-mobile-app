import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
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
import '../cubit/store_orders_cubit.dart';
import '../cubit/store_products_cubit.dart';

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
    final areaName =
        storage.getServiceAreaName() ?? storage.getServiceAreaId() ?? '—';
    final store = _store;

    return ColoredBox(
      color: AppColors.surface,
      child: RefreshIndicator(
        color: AppColors.primaryDark,
        onRefresh: _refreshStoreProfile,
        child: SingleChildScrollView(
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 14, 16, 32),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 4),
                child: Text(
                  'حساب المتجر',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 19,
                    fontWeight: FontWeight.bold,
                    color: AppColors.textPrimary,
                  ),
                ),
              ),
              const SizedBox(height: 12),

              // Store hero card
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppColors.white,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.primaryLightTint),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.black.withValues(alpha: 0.04),
                      blurRadius: 12,
                      offset: const Offset(0, 3),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(16),
                        border: Border.all(color: AppColors.primaryLightTint),
                      ),
                      child: ClipRRect(
                        borderRadius: BorderRadius.circular(15),
                        child:
                            (store?.imgUrl != null && store!.imgUrl!.isNotEmpty)
                            ? CachedNetworkImage(
                                imageUrl: store.imgUrl!,
                                width: 64,
                                height: 64,
                                fit: BoxFit.cover,
                                errorWidget: (_, _, _) => _storeIcon(),
                              )
                            : _storeIcon(),
                      ),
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
                              color: AppColors.textPrimary,
                            ),
                          ),
                          if (store != null) ...[
                            const SizedBox(height: 2),
                            Text(
                              store.categoryArabicLabel,
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 12.5,
                                color: AppColors.olive,
                              ),
                            ),
                            const SizedBox(height: 8),
                            Row(
                              children: [
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                    horizontal: 10,
                                    vertical: 3,
                                  ),
                                  decoration: BoxDecoration(
                                    color: store.isClosedNow || !store.isActive
                                        ? AppColors.error.withValues(alpha: 0.12)
                                        : AppColors.primaryFaintTint,
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Container(
                                        width: 7,
                                        height: 7,
                                        decoration: BoxDecoration(
                                          color:
                                              store.isClosedNow ||
                                                  !store.isActive
                                              ? AppColors.error
                                              : AppColors.success,
                                          shape: BoxShape.circle,
                                        ),
                                      ),
                                      const SizedBox(width: 6),
                                      Text(
                                        !store.isActive
                                            ? 'المتجر معطّل من الإدارة'
                                            : store.isClosedNow
                                            ? 'مغلق الآن (تتحكم به الإدارة)'
                                            : 'مفتوح الآن',
                                        style: TextStyle(
                                          fontFamily: 'Cairo',
                                          fontSize: 11,
                                          fontWeight: FontWeight.bold,
                                          color:
                                              store.isClosedNow ||
                                                  !store.isActive
                                              ? AppColors.errorDark
                                              : AppColors.primaryDark,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                if (_loading) ...[
                                  const SizedBox(width: 8),
                                  const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: AppLoadingIndicator(
                                      size: 14,
                                      strokeWidth: 2,
                                    ),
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

              // Live quick overview stats strip (powered by shell cubits)
              const SizedBox(height: 12),
              const _StoreOverviewStatsStrip(),

              const SizedBox(height: 16),

              // Prominent switch-to-customer button on Store profile screen
              const RoleSwitchCard(currentApiRole: 'STORE'),

              const SizedBox(height: 20),

              AccountSection(
                title: 'بيانات المتجر',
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

              const SizedBox(height: 20),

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
                                if (mounted) {
                                  setState(() => _isLoggingOut = false);
                                }
                              }
                            },
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size(0, 50),
                        backgroundColor: AppColors.white,
                        foregroundColor: AppColors.error,
                        side: const BorderSide(
                          color: AppColors.errorBorder,
                          width: 1.2,
                        ),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(14),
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
                          fontSize: 14.5,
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
      ),
    );
  }

  Widget _storeIcon() => Container(
    width: 64,
    height: 64,
    color: AppColors.primaryFaintTint,
    child: const Icon(
      Icons.storefront_rounded,
      size: 30,
      color: AppColors.primaryDark,
    ),
  );
}

class _StoreOverviewStatsStrip extends StatelessWidget {
  const _StoreOverviewStatsStrip();

  @override
  Widget build(BuildContext context) {
    final ordersCubit = context.read<StoreOrdersCubit?>();
    final productsCubit = context.read<StoreProductsCubit?>();
    if (ordersCubit == null || productsCubit == null) {
      return const SizedBox.shrink();
    }

    return BlocBuilder<StoreOrdersCubit, StoreOrdersState>(
      builder: (context, ordersState) {
        return BlocBuilder<StoreProductsCubit, StoreProductsState>(
          builder: (context, productsState) {
            final activeOrders = ordersState.activeOrders.length;
            final totalProducts = productsState.products.length;
            final activeOffers = productsState.products
                .where((p) => p.hasActiveOffer)
                .length;

            return Row(
              children: [
                Expanded(
                  child: _AccountMiniStat(
                    icon: Icons.receipt_long_rounded,
                    label: 'طلبات نشطة',
                    value: '$activeOrders',
                    accent: AppColors.busy,
                    tint: AppColors.busy.withValues(alpha: 0.09),
                    onTap: () => context.go('/store/orders'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _AccountMiniStat(
                    icon: Icons.inventory_2_rounded,
                    label: 'المنتجات',
                    value: '$totalProducts',
                    accent: AppColors.primaryDark,
                    tint: AppColors.primaryFaintTint,
                    onTap: () => context.go('/store/products'),
                  ),
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: _AccountMiniStat(
                    icon: Icons.local_offer_rounded,
                    label: 'العروض',
                    value: '$activeOffers',
                    accent: AppColors.errorDark,
                    tint: AppColors.error.withValues(alpha: 0.08),
                    onTap: () => context.go('/store/offers'),
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }
}

class _AccountMiniStat extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;
  final Color accent;
  final Color tint;
  final VoidCallback onTap;

  const _AccountMiniStat({
    required this.icon,
    required this.label,
    required this.value,
    required this.accent,
    required this.tint,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Material(
      color: AppColors.white,
      borderRadius: BorderRadius.circular(16),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  color: tint,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Icon(icon, size: 18, color: accent),
              ),
              const SizedBox(height: 6),
              Text(
                value,
                style: TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 17,
                  fontWeight: FontWeight.bold,
                  color: accent,
                ),
              ),
              Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontSize: 11,
                  fontWeight: FontWeight.w600,
                  color: AppColors.olive,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
