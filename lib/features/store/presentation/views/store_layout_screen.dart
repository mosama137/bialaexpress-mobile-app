import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/services/notification_store.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_content.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/branded_app_bar.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../cubit/store_orders_cubit.dart';
import '../cubit/store_products_cubit.dart';

class StoreLayoutScreen extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const StoreLayoutScreen({super.key, required this.navigationShell});

  Future<void> _handleBackGesture(BuildContext context) async {
    if (navigationShell.currentIndex != 0) {
      navigationShell.goBranch(0);
      return;
    }
    final shouldExit = await AppDialog.confirm(
      context,
      title: 'الخروج من التطبيق',
      message: 'هل تريد إغلاق التطبيق؟',
      primaryLabel: 'خروج',
      secondaryLabel: 'إلغاء',
      isDestructive: true,
    );
    if (shouldExit == true) {
      SystemNavigator.pop();
    }
  }

  @override
  Widget build(BuildContext context) {
    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop) _handleBackGesture(context);
      },
      child: Scaffold(
        backgroundColor: AppColors.surface,
        appBar: BrandedAppBar(
          toolbarHeight: BrandedAppBar.heightFor(context),
          trailingActions: [
            StreamBuilder<void>(
              stream: getIt.isRegistered<NotificationStore>()
                  ? getIt<NotificationStore>().changes
                  : null,
              builder: (context, _) {
                final unread = getIt.isRegistered<NotificationStore>()
                    ? getIt<NotificationStore>().unreadCount
                    : 0;
                return IconButton(
                  tooltip: 'الإشعارات',
                  onPressed: () => context.push('/notifications'),
                  icon: Badge(
                    isLabelVisible: unread > 0,
                    backgroundColor: AppColors.primary,
                    child: const Icon(
                      Icons.notifications_none_rounded,
                      color: AppColors.primaryDark,
                    ),
                  ),
                );
              },
            ),
          ],
        ),
        body: AppContent(
          bottom: false,
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: Column(
              children: [
                const OfflineBanner(),
                Expanded(child: navigationShell),
              ],
            ),
          ),
        ),
        bottomNavigationBar: Container(
          decoration: BoxDecoration(
            color: AppColors.white,
            border: const Border(
              top: BorderSide(color: AppColors.border, width: 1),
            ),
            boxShadow: [
              BoxShadow(
                color: AppColors.black.withValues(alpha: 0.04),
                blurRadius: 12,
                offset: const Offset(0, -3),
              ),
            ],
          ),
          child: SafeArea(
            top: false,
            bottom: false,
            child: BlocSelector<StoreOrdersCubit, StoreOrdersState, int>(
              selector: (state) => state.activeOrders
                  .where((o) => o.canMarkPrepared)
                  .length,
              builder: (context, pendingOrdersCount) {
                return BlocSelector<
                  StoreProductsCubit,
                  StoreProductsState,
                  int
                >(
                  selector: (state) =>
                      state.products.where((p) => p.hasActiveOffer).length,
                  builder: (context, activeOffersCount) {
                    return BottomNavigationBar(
                      currentIndex: navigationShell.currentIndex,
                      onTap: (index) {
                        HapticFeedback.selectionClick();
                        navigationShell.goBranch(
                          index,
                          initialLocation: index == navigationShell.currentIndex,
                        );
                      },
                      type: BottomNavigationBarType.fixed,
                      backgroundColor: AppColors.white,
                      elevation: 0,
                      selectedItemColor: AppColors.primaryDark,
                      unselectedItemColor: AppColors.olive,
                      selectedLabelStyle: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11.5,
                        fontWeight: FontWeight.bold,
                      ),
                      unselectedLabelStyle: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                      items: [
                        BottomNavigationBarItem(
                          icon: Badge(
                            isLabelVisible: pendingOrdersCount > 0,
                            backgroundColor: AppColors.busy,
                            label: Text(
                              pendingOrdersCount > 99
                                  ? '99+'
                                  : '$pendingOrdersCount',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            child: const Icon(Icons.receipt_long_outlined),
                          ),
                          activeIcon: Badge(
                            isLabelVisible: pendingOrdersCount > 0,
                            backgroundColor: AppColors.busy,
                            label: Text(
                              pendingOrdersCount > 99
                                  ? '99+'
                                  : '$pendingOrdersCount',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            child: const Icon(Icons.receipt_long_rounded),
                          ),
                          label: 'الطلبات',
                        ),
                        const BottomNavigationBarItem(
                          icon: Icon(Icons.inventory_2_outlined),
                          activeIcon: Icon(Icons.inventory_2_rounded),
                          label: 'المنتجات',
                        ),
                        BottomNavigationBarItem(
                          icon: Badge(
                            isLabelVisible: activeOffersCount > 0,
                            backgroundColor: AppColors.primaryDark,
                            label: Text(
                              activeOffersCount > 99
                                  ? '99+'
                                  : '$activeOffersCount',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            child: const Icon(Icons.local_offer_outlined),
                          ),
                          activeIcon: Badge(
                            isLabelVisible: activeOffersCount > 0,
                            backgroundColor: AppColors.primaryDark,
                            label: Text(
                              activeOffersCount > 99
                                  ? '99+'
                                  : '$activeOffersCount',
                              style: const TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 10,
                                fontWeight: FontWeight.bold,
                              ),
                            ),
                            child: const Icon(Icons.local_offer_rounded),
                          ),
                          label: 'العروض',
                        ),
                        const BottomNavigationBarItem(
                          icon: Icon(Icons.storefront_outlined),
                          activeIcon: Icon(Icons.storefront_rounded),
                          label: 'حسابي',
                        ),
                      ],
                    );
                  },
                );
              },
            ),
          ),
        ),
      ),
    );
  }
}
