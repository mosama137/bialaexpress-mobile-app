import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:go_router/go_router.dart';
import '../../../../core/di/injection.dart';
import '../../../../core/services/notification_store.dart';
import '../../../../core/services/order_pressure_controller.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/tour/app_tour_controller.dart';
import '../../../../core/tour/app_tour_help_button.dart';
import '../../../../core/widgets/app_dialog.dart';
import '../../../../core/widgets/app_content.dart';
import '../../../../core/widgets/branded_app_bar.dart';
import '../../../../core/widgets/offline_banner.dart';
import '../../../customer_pricing/presentation/cubit/pricing_cubit.dart';
import '../../../customer_shop/presentation/cubit/shop_cubit.dart';
import '../../../customer_shop/presentation/cubit/shop_state.dart';
import '../../../customer_stores/presentation/cubit/shop_stores_cubit.dart';

class CustomerLayoutScreen extends StatefulWidget {
  final StatefulNavigationShell navigationShell;

  const CustomerLayoutScreen({super.key, required this.navigationShell});

  @override
  State<CustomerLayoutScreen> createState() => _CustomerLayoutScreenState();
}

class _CustomerLayoutScreenState extends State<CustomerLayoutScreen> {
  final _tours = AppTourRegistry();
  StatefulNavigationShell get navigationShell => widget.navigationShell;
  static const _tabTours = [
    'home_screen_tour',
    'shipping_type_screen_tour',
    'history_screen_tour',
    'profile_screen_tour',
  ];

  @override
  void initState() {
    super.initState();
    // Warms up the pricing fetch as soon as the customer session starts,
    // instead of racing it against the shop/shipping screens a few taps later.
    if (getIt.isRegistered<PricingCubit>()) {
      getIt<PricingCubit>();
    }
    // Same warm-up for the admin-managed store names and order pressure.
    if (getIt.isRegistered<ShopStoresCubit>()) {
      getIt<ShopStoresCubit>().load();
    }
    if (getIt.isRegistered<OrderPressureController>()) {
      getIt<OrderPressureController>().refresh();
    }
  }

  @override
  void dispose() {
    _tours.cancelAll();
    _tours.dispose();
    super.dispose();
  }

  // This shell is the root of the customer tab stack — there's nothing left
  // for the system back gesture/button to pop to, so by default it exits
  // the app immediately with no confirmation. Pressing back from a
  // non-home tab goes to the home tab first (standard bottom-nav
  // behavior); only pressing back while already on the home tab prompts to
  // exit.
  Future<void> _handleBackGesture(BuildContext context) async {
    if (navigationShell.currentIndex != 0) {
      _tours.cancelAll();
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
    // Subscribe to the shell route too: nested tab routes can remain current
    // while a root-navigator page is covering the whole customer shell.
    final route = ModalRoute.of(context);
    return AppTourScope(
      registry: _tours,
      isCurrent: () => mounted && (route?.isCurrent ?? true),
      child: PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) {
          if (!didPop) _handleBackGesture(context);
        },
        child: Scaffold(
          backgroundColor: AppColors.white,
          appBar: BrandedAppBar(
            toolbarHeight: BrandedAppBar.heightFor(context, withDeliveryAddress: true),
            showDeliveryAddress: true,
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
                    onPressed: () {
                      _tours.cancelAll();
                      context.push('/notifications');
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
              BlocBuilder<ShopCubit, ShopState>(
                bloc: getIt<ShopCubit>(),
                builder: (context, state) {
                  final itemCount = state.cart.fold<int>(
                    0,
                    (sum, place) => sum + place.items.length,
                  );
                  return IconButton(
                    tooltip: 'سلة التسوق',
                    onPressed: () {
                      _tours.cancelAll();
                      context.push('/customer/shop/cart');
                    },
                    icon: Badge(
                      label: Text(itemCount > 99 ? '99+' : '$itemCount'),
                      isLabelVisible: itemCount > 0,
                      backgroundColor: AppColors.primary,
                      child: const Icon(
                        Icons.shopping_cart_outlined,
                        color: AppColors.primaryDark,
                      ),
                    ),
                  );
                },
              ),
              ListenableBuilder(
                listenable: _tours,
                builder: (_, _) => AppTourHelpButton(
                  controller: _tours[_tabTours[navigationShell.currentIndex]],
                ),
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
              type: BottomNavigationBarType.fixed,
              currentIndex: navigationShell.currentIndex,
              onTap: (index) {
                _tours.cancelAll();
                navigationShell.goBranch(
                  index,
                  initialLocation: index == navigationShell.currentIndex,
                );
              },
              selectedLabelStyle: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
              ),
              unselectedLabelStyle: const TextStyle(fontFamily: 'Cairo'),
              selectedItemColor: AppColors.primaryDark,
              unselectedItemColor: AppColors.textSecondary,
              backgroundColor: AppColors.white,
              elevation: 8,
              items: const [
                BottomNavigationBarItem(
                  icon: Icon(Icons.storefront_rounded),
                  label: 'تسوق',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.local_shipping_outlined),
                  label: 'شحن',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.history_rounded),
                  label: 'سجل',
                ),
                BottomNavigationBarItem(
                  icon: Icon(Icons.person_rounded),
                  label: 'حسابي',
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
