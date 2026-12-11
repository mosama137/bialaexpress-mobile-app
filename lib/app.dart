import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'core/di/injection.dart';
import 'core/network/api_client.dart';
import 'core/services/app_rating_service.dart';
import 'core/services/storage_service.dart';
import 'core/services/coverage_controller.dart';
import 'core/services/notification_store.dart';
import 'core/services/order_pressure_controller.dart';
import 'core/services/user_profile_service.dart';
import 'core/services/fcm_service.dart';
import 'core/theme/app_theme.dart';
import 'core/router/app_router.dart';
import 'core/widgets/coverage_check_host.dart';
import 'core/widgets/rating_prompt_host.dart';
import 'core/widgets/service_area_picker.dart';
import 'core/widgets/whats_new_host.dart';
import 'features/customer_pricing/presentation/cubit/pricing_cubit.dart';
import 'features/customer_history/data/orders_history_store.dart';
import 'features/driver_home/presentation/cubit/driver_session_cubit.dart';

class App extends StatefulWidget {
  const App({super.key});

  @override
  State<App> createState() => _AppState();
}

class _AppState extends State<App> with WidgetsBindingObserver {
  static const _resumeRefreshThrottle = Duration(seconds: 20);
  DateTime? _lastResumeRefreshAt;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        getIt<ApiClient>().checkAppCompatibility();
      }
    });
    // Start the rating-prompt age window at first app launch, not at the
    // user's first visit to a home tab.
    getIt<AppRatingService>();
    if (getIt<StorageService>().getUserRole() != null) {
      getIt<ApiClient>().ensureFreshSession();
      getIt<UserProfileService>().refresh();
      getIt<FcmService>().syncTokenWithBackend();
    }
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    getIt<CoverageController>().onLifecycleState(state);
    if (getIt.isRegistered<DriverSessionCubit>()) {
      if (state == AppLifecycleState.paused ||
          state == AppLifecycleState.hidden ||
          state == AppLifecycleState.detached) {
        getIt<DriverSessionCubit>().setAppForegrounded(false);
      } else if (state == AppLifecycleState.resumed) {
        getIt<DriverSessionCubit>().setAppForegrounded(true);
      }
    }
    // FirebaseMessaging.onMessage only fires while foregrounded, so a push
    // that arrives while backgrounded never nudges history/home to refetch.
    // Catch up here instead of leaving the UI stale until a manual pull.
    if (state == AppLifecycleState.resumed) {
      final now = DateTime.now();
      final recentlyRefreshed = _lastResumeRefreshAt != null &&
          now.difference(_lastResumeRefreshAt!) < _resumeRefreshThrottle;
      if (recentlyRefreshed) return;
      _lastResumeRefreshAt = now;

      getIt<ApiClient>().checkAppCompatibility();
      getIt<ApiClient>().ensureFreshSession();
      if (getIt.isRegistered<NotificationStore>()) {
        getIt<NotificationStore>().reload();
      }
      final storage = getIt<StorageService>();
      final role = storage.getUserRole();
      if (!storage.isLoggingOut && role == 'driver') {
        getIt<DriverSessionCubit>().refreshNow();
      } else if (!storage.isLoggingOut && role == 'store') {
        if (getIt.isRegistered<FcmService>()) {
          getIt<FcmService>().storeOrdersChanged.value++;
        }
      } else if (!storage.isLoggingOut && role == 'customer') {
        getIt<OrdersHistoryStore>().notifyOrdersChanged();
        getIt<OrderPressureController>().refresh(force: true);
        getIt<UserProfileService>().refresh();
        if (getIt.isRegistered<PricingCubit>()) {
          getIt<PricingCubit>().load(force: true);
        }
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp.router(
      title: 'ع السريع بيلا',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.lightTheme,
      themeMode: ThemeMode.light, // Strictly enforce light mode
      builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
        value: AppTheme.systemOverlayStyle,
        child: RatingPromptHost(
          router: appRouter,
          child: MandatoryServiceAreaHost(
            router: appRouter,
            child: WhatsNewHost(
              router: appRouter,
              child: CoverageCheckHost(
                controller: getIt<CoverageController>(),
                router: appRouter,
                navigationObserver: coverageNavigationObserver,
                child: child ?? const SizedBox.shrink(),
              ),
            ),
          ),
        ),
      ),
      locale: const Locale('ar', 'AE'), // Enforce Arabic RTL globally
      supportedLocales: const [Locale('ar', 'AE')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      routerConfig: appRouter,
    );
  }
}
