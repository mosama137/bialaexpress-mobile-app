import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import '../../features/splash/presentation/views/splash_screen.dart';
import '../../features/onboarding/presentation/views/onboarding_screen.dart';
import '../../features/auth/presentation/views/login_screen.dart';
import '../../features/customer_layout/presentation/views/customer_layout_screen.dart';
import '../../features/driver_home/presentation/views/driver_layout_screen.dart';
import '../../features/customer_home/presentation/cubit/ads_cubit.dart';
import '../../features/customer_home/presentation/cubit/home_cubit.dart';
import '../../features/customer_home/presentation/views/all_offers_screen.dart';
import '../../features/customer_home/presentation/views/home_screen.dart';
import '../../features/customer_products/domain/entities/catalog_product.dart';
import '../../features/customer_profile/presentation/views/profile_screen.dart';
import '../../features/customer_profile/presentation/cubit/profile_cubit.dart';
import '../../features/customer_history/presentation/views/history_screen.dart';
import '../../features/customer_history/presentation/cubit/history_cubit.dart';
import '../../features/customer_shipping/presentation/cubit/shipping_cubit.dart';
import '../../features/customer_shipping/presentation/shipping_request_args.dart';
import '../../features/customer_shipping/presentation/views/shipping_request_screen.dart';
import '../../features/customer_shipping/presentation/views/shipping_scope_screen.dart';
import '../../features/customer_shipping/presentation/views/shipping_type_selection_screen.dart';
import '../../features/customer_products/presentation/product_catalog_factory.dart';
import '../../features/customer_shop/presentation/cubit/shop_cubit.dart';
import '../../features/customer_shop/presentation/views/shop_item_entry_screen.dart';
import '../../features/customer_shop/presentation/views/shop_cart_screen.dart';
import '../../features/customer_stores/presentation/cubit/shop_stores_cubit.dart';
import '../../features/customer_stores/presentation/views/store_selection_screen.dart';
import '../../features/customer_order_details/presentation/cubit/order_details_cubit.dart';
import '../../features/customer_order_details/presentation/views/order_details_screen.dart';
import '../../features/customer_pricing/presentation/cubit/pricing_cubit.dart';
import '../../features/notifications/presentation/views/notifications_screen.dart';

import '../../features/driver_home/presentation/cubit/driver_session_cubit.dart';
import '../../features/driver_dashboard/presentation/views/driver_dashboard_screen.dart';
import '../../features/driver_order_details/presentation/views/active_order_details_screen.dart';
import '../../features/driver_order_details/presentation/views/order_completion_screen.dart';
import '../../features/driver_earnings/presentation/views/driver_earnings_screen.dart';
import '../../features/driver_earnings/presentation/cubit/driver_stats_cubit.dart';
import '../../features/driver_profile/presentation/views/driver_profile_screen.dart';
import '../../features/driver_profile/presentation/cubit/driver_profile_cubit.dart';
import '../../features/store/presentation/cubit/store_orders_cubit.dart';
import '../../features/store/presentation/cubit/store_products_cubit.dart';
import '../../features/store/presentation/views/store_account_screen.dart';
import '../../features/store/presentation/views/store_layout_screen.dart';
import '../../features/store/presentation/views/store_offers_screen.dart';
import '../../features/store/presentation/views/store_order_details_screen.dart';
import '../../features/store/presentation/views/store_orders_screen.dart';
import '../../features/store/presentation/views/store_products_screen.dart';

import '../../features/maintenance/presentation/views/maintenance_screen.dart';

import '../di/injection.dart';
import '../network/maintenance_notifier.dart';
import '../network/update_required_notifier.dart';
import '../widgets/update_required_screen.dart';
import '../widgets/coverage_check_host.dart';
import '../services/storage_service.dart';

final GlobalKey<NavigatorState> rootNavigatorKey = GlobalKey<NavigatorState>(
  debugLabel: 'root',
);
final GlobalKey<NavigatorState> _rootNavigatorKey = rootNavigatorKey;

final coverageNavigationObserver = CoverageNavigationObserver();

final GoRouter appRouter = GoRouter(
  navigatorKey: _rootNavigatorKey,
  observers: [coverageNavigationObserver],
  initialLocation: '/splash',
  // Flipping maintenance on/off must re-run the redirect below immediately,
  // not wait for the next navigation.
  refreshListenable: Listenable.merge([
    maintenanceNotifier,
    updateRequiredNotifier,
  ]),
  redirect: (context, state) {
    final location = state.uri.toString();
    if (updateRequiredNotifier.value) {
      return location == '/update-required' ? null : '/update-required';
    }
    if (location == '/update-required') return '/splash';

    // 0. Maintenance beats everything: the backend 503s every /api/v1 route,
    // so onboarding, login and every logged-in screen are equally useless.
    if (maintenanceNotifier.isDown) {
      if (location != '/maintenance') {
        maintenanceNotifier.returnLocation = location;
        return '/maintenance';
      }
      return null;
    }
    if (location == '/maintenance') {
      final back = maintenanceNotifier.returnLocation ?? '/splash';
      maintenanceNotifier.returnLocation = null;
      // Fall through the normal guards below rather than returning `back`
      // blind — the session may have expired during the outage, in which
      // case those rules bounce this to /login as usual.
      return back == '/maintenance' ? '/splash' : back;
    }

    final storage = getIt<StorageService>();
    final isOnboardingCompleted = storage.isOnboardingCompleted();
    final role = storage.getUserRole();
    final isLoggedIn = role != null;

    // 1. Enforce onboarding first
    if (!isOnboardingCompleted) {
      if (location != '/onboarding' && location != '/splash') {
        return '/onboarding';
      }
      return null;
    }

    // 2. Enforce login if not logged in
    if (!isLoggedIn) {
      if (location != '/login' && location != '/splash') {
        return '/login';
      }
      return null;
    }

    // 3. If logged in, redirect away from entry pages — NOT '/splash': it's
    // meant to always show fully on cold start (its own timer moves on to
    // '/onboarding' after 2.5s), so it must never be bounced away from
    // immediately just because the user is already logged in.
    if (location == '/login' || location == '/onboarding') {
      if (role == 'customer') {
        return '/customer/home';
      } else if (role == 'driver') {
        return '/driver/home';
      } else if (role == 'store') {
        return '/store/orders';
      }
    }

    return null;
  },
  routes: [
    GoRoute(
      path: '/update-required',
      builder: (context, state) => const UpdateRequiredScreen(),
    ),
    // ── Splash Route ──────────────────────────────────────────────────────────
    GoRoute(path: '/splash', builder: (context, state) => const SplashScreen()),

    // ── Maintenance Route ─────────────────────────────────────────────────────
    GoRoute(
      path: '/maintenance',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const MaintenanceScreen(),
    ),

    // ── Onboarding Route ──────────────────────────────────────────────────────
    GoRoute(
      path: '/onboarding',
      builder: (context, state) => const OnboardingScreen(),
    ),

    // ── Login Route ───────────────────────────────────────────────────────────
    GoRoute(path: '/login', builder: (context, state) => const LoginScreen()),

    GoRoute(
      path: '/customer/shipping_request/scope',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) {
        final extra = state.extra;
        final args = extra is ShippingRequestArgs
            ? extra
            : const ShippingRequestArgs();
        return ShippingScopeScreen(args: args);
      },
    ),

    GoRoute(
      path: '/customer/shipping_request',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) {
        final extra = state.extra;
        final args = extra is ShippingRequestArgs
            ? extra
            : ShippingRequestArgs(
                isOutside: extra is bool ? extra : false,
              );
        return MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (context) =>
                  getIt<ShippingCubit>()..init(args.isOutside ?? false),
            ),
            BlocProvider.value(value: getIt<PricingCubit>()),
          ],
          child: ShippingRequestScreen(args: args),
        );
      },
    ),

    GoRoute(
      path: '/customer/shop',
      redirect: (context, state) => '/customer/home',
    ),

    GoRoute(
      path: '/customer/shop/stores',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) {
        final categoryTitle = state.extra as String? ?? 'سوبرماركت';
        return MultiBlocProvider(
          providers: [
            BlocProvider.value(value: getIt<ShopStoresCubit>()),
            BlocProvider.value(value: getIt<ShopCubit>()),
          ],
          child: StoreSelectionScreen(categoryTitle: categoryTitle),
        );
      },
    ),

    GoRoute(
      path: '/customer/shop/items',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) {
        final extra = state.extra;
        final category = extra is ShopItemEntryArgs
            ? extra.category
            : extra as String? ?? 'محلات اخرى';
        final existingItems = extra is ShopItemEntryArgs
            ? extra.existingItems
            : null;
        final existingPlaceName = extra is ShopItemEntryArgs
            ? extra.existingPlaceName
            : null;
        final existingPlaceCategory = extra is ShopItemEntryArgs
            ? extra.existingPlaceCategory
            : null;
        final initialEntryMode = extra is ShopItemEntryArgs
            ? extra.initialEntryMode
            : null;
        return MultiBlocProvider(
          providers: [
            BlocProvider.value(value: getIt<ShopCubit>()),
            BlocProvider.value(value: getIt<ShopStoresCubit>()),
          ],
          child: ShopItemEntryScreen(
            category: category,
            existingItems: existingItems,
            existingPlaceName: existingPlaceName,
            existingPlaceCategory: existingPlaceCategory,
            productCatalogFactory: createProductCatalogCubit,
            initialEntryMode: initialEntryMode,
          ),
        );
      },
    ),

    GoRoute(
      path: '/customer/shop/cart',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => MultiBlocProvider(
        providers: [
          BlocProvider.value(value: getIt<ShopCubit>()),
          BlocProvider.value(value: getIt<PricingCubit>()),
        ],
        child: const ShopCartScreen(),
      ),
    ),

    GoRoute(
      path: '/customer/offers',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) {
        final extra = state.extra;
        final initialOffers =
            extra is List<CatalogProduct> ? extra : null;
        return MultiBlocProvider(
          providers: [
            BlocProvider.value(value: getIt<ShopCubit>()),
            BlocProvider.value(value: getIt<ShopStoresCubit>()),
          ],
          child: AllOffersScreen(initialOffers: initialOffers),
        );
      },
    ),

    GoRoute(
      path: '/notifications',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) => const NotificationsScreen(),
    ),

    GoRoute(
      path: '/customer/order_details/:id',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) {
        final id = state.pathParameters['id'] ?? '';
        return BlocProvider(
          create: (context) => getIt<OrderDetailsCubit>()..loadOrderDetails(id),
          child: OrderDetailsScreen(orderId: id),
        );
      },
    ),

    GoRoute(
      path: '/driver/order_details/:id',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) {
        final id = state.pathParameters['id'] ?? '';
        return MultiBlocProvider(
          providers: [
            BlocProvider.value(value: getIt<DriverSessionCubit>()),
            BlocProvider.value(value: getIt<ShopStoresCubit>()),
          ],
          child: ActiveOrderDetailsScreen(orderId: id),
        );
      },
    ),

    GoRoute(
      path: '/driver/order_details/:id/complete',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) {
        final id = state.pathParameters['id'] ?? '';
        return BlocProvider.value(
          value: getIt<DriverSessionCubit>(),
          child: OrderCompletionScreen(orderId: id),
        );
      },
    ),

    GoRoute(
      path: '/store/orders/:shopOrderId',
      parentNavigatorKey: _rootNavigatorKey,
      builder: (context, state) {
        final shopOrderId =
            int.tryParse(state.pathParameters['shopOrderId'] ?? '') ?? 0;
        final extra = state.extra;
        if (extra is StoreOrderDetailsArgs) {
          return BlocProvider.value(
            value: extra.cubit,
            child: StoreOrderDetailsScreen(
              shopOrderId: shopOrderId,
              initialOrder: extra.order,
            ),
          );
        }
        return BlocProvider(
          create: (context) => getIt<StoreOrdersCubit>()..loadAll(),
          child: StoreOrderDetailsScreen(shopOrderId: shopOrderId),
        );
      },
    ),

    // ── Customer Layout Shell Route ───────────────────────────────────────────
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return MultiBlocProvider(
          providers: [
            BlocProvider(create: (context) => getIt<AdsCubit>()),
            BlocProvider.value(value: getIt<ShopCubit>()),
            BlocProvider.value(value: getIt<ShopStoresCubit>()),
          ],
          child: CustomerLayoutScreen(navigationShell: navigationShell),
        );
      },
      branches: [
        // Home Branch
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/customer',
              redirect: (context, state) => '/customer/home',
            ),
            GoRoute(
              path: '/customer/home',
              builder: (context, state) => BlocProvider(
                create: (context) => getIt<HomeCubit>()..loadRecentActivities(),
                child: const HomeScreen(),
              ),
              routes: const [],
            ),
          ],
        ),
        // Shipping Branch
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/customer/shipping_type',
              builder: (context, state) => const ShippingTypeSelectionScreen(),
            ),
          ],
        ),
        // History Branch
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/customer/history',
              builder: (context, state) => BlocProvider(
                create: (context) => getIt<HistoryCubit>()..loadHistory(),
                child: const HistoryScreen(),
              ),
            ),
          ],
        ),
        // Profile Branch
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/customer/profile',
              builder: (context, state) => BlocProvider(
                create: (context) => getIt<ProfileCubit>()..loadProfile(),
                child: const ProfileScreen(),
              ),
            ),
          ],
        ),
      ],
    ),

    // ── Driver Layout Shell Route ─────────────────────────────────────────────
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return BlocProvider.value(
          value: getIt<DriverSessionCubit>()..ensureStarted(),
          child: DriverLayoutScreen(navigationShell: navigationShell),
        );
      },
      branches: [
        // Home Branch
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/driver',
              redirect: (context, state) => '/driver/home',
            ),
            GoRoute(
              path: '/driver/home',
              builder: (context, state) => const DriverDashboardScreen(),
            ),
          ],
        ),
        // Earnings Branch
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/driver/earnings',
              builder: (context, state) => BlocProvider(
                create: (context) => getIt<DriverStatsCubit>()..loadStats(),
                child: const DriverEarningsScreen(),
              ),
            ),
          ],
        ),
        // Profile Branch
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/driver/profile',
              builder: (context, state) => BlocProvider(
                create: (context) => getIt<DriverProfileCubit>()..loadProfile(),
                child: const DriverProfileScreen(),
              ),
            ),
          ],
        ),
      ],
    ),

    // ── Store Layout Shell Route ──────────────────────────────────────────────
    StatefulShellRoute.indexedStack(
      builder: (context, state, navigationShell) {
        return MultiBlocProvider(
          providers: [
            BlocProvider(
              create: (context) => getIt<StoreOrdersCubit>()..loadAll(),
            ),
            BlocProvider(
              create: (context) => getIt<StoreProductsCubit>()..load(),
            ),
          ],
          child: StoreLayoutScreen(navigationShell: navigationShell),
        );
      },
      branches: [
        // Store Orders Branch
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/store',
              redirect: (context, state) => '/store/orders',
            ),
            GoRoute(
              path: '/store/orders',
              builder: (context, state) => const StoreOrdersScreen(),
            ),
          ],
        ),
        // Store Products Branch
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/store/products',
              builder: (context, state) => const StoreProductsScreen(),
            ),
          ],
        ),
        // Store Offers Branch
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/store/offers',
              builder: (context, state) => const StoreOffersScreen(),
            ),
          ],
        ),
        // Store Account Branch
        StatefulShellBranch(
          routes: [
            GoRoute(
              path: '/store/account',
              builder: (context, state) => const StoreAccountScreen(),
            ),
          ],
        ),
      ],
    ),
  ],
);
