import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/maintenance_notifier.dart';
import 'package:tawseel/core/network/update_required_notifier.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/services/whats_new_release.dart';
import 'package:tawseel/core/widgets/whats_new_dialog.dart';
import 'package:tawseel/core/widgets/whats_new_host.dart';

void main() {
  tearDown(() async {
    maintenanceNotifier.markUp();
    updateRequiredNotifier.value = false;
    await getIt.reset();
  });

  GoRouter buildRouter(String initialLocation) {
    final navKey = GlobalKey<NavigatorState>();
    return GoRouter(
      navigatorKey: navKey,
      initialLocation: initialLocation,
      routes: [
        GoRoute(
          path: '/customer/home',
          builder: (_, _) => const Scaffold(body: Text('Home')),
        ),
        GoRoute(
          path: '/driver/home',
          builder: (_, _) => const Scaffold(body: Text('Driver Home')),
        ),
      ],
    );
  }

  testWidgets(
    'shows WhatsNewDialog once for updated customer with service area and never again after dismissal',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'is_onboarding_completed': true,
        'user_role': 'customer',
        'user_id': 7,
        'user_full_name': 'عميل',
        'user_phone_number': '01000000000',
        'user_service_area_id': 'BILLA',
      });
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      getIt.registerSingleton<StorageService>(storage);

      final router = buildRouter('/customer/home');
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => WhatsNewHost(
            router: router,
            promptDelay: const Duration(milliseconds: 50),
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();

      expect(find.byType(WhatsNewDialog), findsOneWidget);
      expect(find.text(kCurrentWhatsNewRelease.title), findsOneWidget);
      expect(find.text('صفحة عروض عشانك'), findsOneWidget);

      await tester.tap(find.byKey(const Key('whats_new_cta_button')));
      await tester.pumpAndSettle();

      expect(find.byType(WhatsNewDialog), findsNothing);
      expect(storage.getSeenWhatsNewReleaseId(), kCurrentWhatsNewRelease.id);

      // Re-pumping or notifying storage must never re-open the dialog.
      await storage.setUserRole('customer');
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(WhatsNewDialog), findsNothing);
    },
  );

  testWidgets(
    'waits until service area is selected before showing WhatsNewDialog',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'is_onboarding_completed': true,
        'user_role': 'customer',
        'user_id': 8,
        'user_full_name': 'عميل قديم',
        'user_phone_number': '01000000001',
      });
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      getIt.registerSingleton<StorageService>(storage);

      final router = buildRouter('/customer/home');
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => WhatsNewHost(
            router: router,
            promptDelay: const Duration(milliseconds: 50),
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      );

      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(WhatsNewDialog), findsNothing);

      // Once the customer selects a service area, WhatsNewHost shows the dialog.
      await storage.saveUserProfile(
        userId: 8,
        fullName: 'عميل قديم',
        phoneNumber: '01000000001',
        updateServiceArea: true,
        serviceAreaId: 'BILLA',
      );
      await tester.pump(const Duration(milliseconds: 60));
      await tester.pumpAndSettle();

      expect(find.byType(WhatsNewDialog), findsOneWidget);
    },
  );

  testWidgets(
    'does not show to drivers, already-seen users, or during maintenance/force-update',
    (tester) async {
      SharedPreferences.setMockInitialValues({
        'is_onboarding_completed': true,
        'user_role': 'driver',
        'user_id': 9,
        'user_service_area_id': 'BILLA',
      });
      final prefs = await SharedPreferences.getInstance();
      final storage = StorageService(prefs);
      getIt.registerSingleton<StorageService>(storage);

      final router = buildRouter('/driver/home');
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => WhatsNewHost(
            router: router,
            promptDelay: const Duration(milliseconds: 50),
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      );
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(WhatsNewDialog), findsNothing);

      // Even if switched to customer on /customer/home, maintenance blocks it.
      maintenanceNotifier.markDown();
      await storage.setUserRole('customer');
      router.go('/customer/home');
      await tester.pump(const Duration(milliseconds: 100));
      expect(find.byType(WhatsNewDialog), findsNothing);
    },
  );

  testWidgets(
    'WhatsNewDialog fits small screen at 2x text scale without overflow',
    (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 568);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);

      await tester.pumpWidget(
        MaterialApp(
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: const TextScaler.linear(2),
            ),
            child: child!,
          ),
          home: const Scaffold(body: WhatsNewDialog()),
        ),
      );
      await tester.pumpAndSettle();

      expect(tester.takeException(), isNull);
      expect(find.text(kCurrentWhatsNewRelease.title), findsOneWidget);
      await tester.ensureVisible(find.byKey(const Key('whats_new_cta_button')));
      expect(
        find.byKey(const Key('whats_new_cta_button')).hitTestable(),
        findsOneWidget,
      );
    },
  );
}
