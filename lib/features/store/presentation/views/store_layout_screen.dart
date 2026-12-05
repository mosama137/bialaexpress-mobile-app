import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../../../core/di/injection.dart';
import '../../../../core/services/notification_store.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/app_content.dart';
import '../../../../core/widgets/branded_app_bar.dart';
import '../../../../core/widgets/offline_banner.dart';

class StoreLayoutScreen extends StatelessWidget {
  final StatefulNavigationShell navigationShell;

  const StoreLayoutScreen({super.key, required this.navigationShell});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.white,
      appBar: BrandedAppBar(
        toolbarHeight: BrandedAppBar.heightFor(context),
        trailingActions: [
          StatefulBuilder(
            builder: (context, setState) {
              final unread = getIt<NotificationStore>().unreadCount;
              return IconButton(
                tooltip: 'الإشعارات',
                onPressed: () async {
                  await context.push('/notifications');
                  if (context.mounted) setState(() {});
                },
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
      bottomNavigationBar: SafeArea(
        top: false,
        bottom: false,
        child: BottomNavigationBar(
          currentIndex: navigationShell.currentIndex,
          onTap: (index) {
            navigationShell.goBranch(
              index,
              initialLocation: index == navigationShell.currentIndex,
            );
          },
          type: BottomNavigationBarType.fixed,
          selectedItemColor: AppColors.primaryDark,
          unselectedItemColor: AppColors.textSecondary,
          selectedLabelStyle: const TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.bold,
          ),
          unselectedLabelStyle: const TextStyle(fontFamily: 'Cairo'),
          items: const [
            BottomNavigationBarItem(
              icon: Icon(Icons.receipt_long_rounded),
              label: 'الطلبات',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.inventory_2_rounded),
              label: 'المنتجات',
            ),
            BottomNavigationBarItem(
              icon: Icon(Icons.storefront_rounded),
              label: 'حسابي',
            ),
          ],
        ),
      ),
    );
  }
}
