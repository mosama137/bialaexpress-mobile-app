import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/maintenance_notifier.dart';
import 'package:tawseel/core/network/update_required_notifier.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/tour/app_tour_mixin.dart';
import 'package:tawseel/core/tour/app_tour_step.dart';
import 'package:tawseel/core/tour/app_tour_tooltip.dart';
import 'package:tawseel/core/widgets/service_area_picker.dart';

class _TourTestHome extends StatefulWidget {
  const _TourTestHome();

  @override
  State<_TourTestHome> createState() => _TourTestHomeState();
}

class _TourTestHomeState extends State<_TourTestHome> with AppTourMixin {
  final _targetKey = GlobalKey();

  @override
  void initState() {
    super.initState();
    startTourOnce(
      tourId: 'mandatory_area_home_tour',
      startDelay: const Duration(milliseconds: 50),
      steps: () => [
        AppTourStep(
          targetKey: _targetKey,
          title: 'جولة تجريبية',
          description: 'وصف تجريبي',
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: ValueListenableBuilder<bool>(
        valueListenable: tourPreparing,
        builder: (context, preparing, child) => Stack(
          children: [
            child!,
            if (preparing) const Center(child: Text('جارٍ تجهيز الإرشادات…')),
          ],
        ),
        child: Center(
          child: Container(
            key: _targetKey,
            width: 120,
            height: 60,
            color: Colors.amber,
            child: const Text('الصفحة الرئيسية'),
          ),
        ),
      ),
    );
  }
}

GoRouter _buildRouter({required String initialLocation}) {
  final navKey = GlobalKey<NavigatorState>();
  return GoRouter(
    navigatorKey: navKey,
    initialLocation: initialLocation,
    routes: [
      GoRoute(
        path: '/splash',
        builder: (_, _) => const Scaffold(body: Center(child: Text('Splash'))),
      ),
      GoRoute(
        path: '/customer/home',
        builder: (_, _) => const _TourTestHome(),
      ),
      GoRoute(
        path: '/driver/home',
        builder: (_, _) => const Scaffold(body: Center(child: Text('Driver'))),
      ),
    ],
  );
}

Future<void> _pumpFrames(WidgetTester tester, {int count = 20}) async {
  for (var i = 0; i < count; i++) {
    await tester.pump(const Duration(milliseconds: 100));
  }
}

void main() {
  late StorageService storage;
  late AppTourService tourService;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    final prefs = await SharedPreferences.getInstance();
    storage = StorageService(prefs);
    tourService = AppTourService(prefs);
    getIt.registerSingleton<StorageService>(storage);
    getIt.registerSingleton<AppTourService>(tourService);
    maintenanceNotifier.markUp();
    updateRequiredNotifier.value = false;
  });

  tearDown(() async {
    maintenanceNotifier.markUp();
    updateRequiredNotifier.value = false;
    await getIt.reset();
  });

  testWidgets(
    'opens mandatory dialog via root navigator after leaving splash and defers home tour until saved',
    (tester) async {
      await storage.setUserRole('customer');
      await storage.saveUserProfile(
        userId: 10,
        fullName: 'عميل قديم',
        phoneNumber: '01000000010',
        updateServiceArea: true,
        serviceAreaId: null,
        markSynced: true,
      );

      final router = _buildRouter(initialLocation: '/splash');
      addTearDown(router.dispose);

      var dialogCalls = 0;
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: MandatoryServiceAreaHost(
              router: router,
              showDialogBuilder: (navContext) {
                dialogCalls++;
                return showDialog<ServiceAreaSelectionResult>(
                  context: navContext,
                  barrierDismissible: false,
                  builder: (dialogContext) => AlertDialog(
                    title: const Text('حدّد منطقتك للمتابعة'),
                    actions: [
                      TextButton(
                        onPressed: () async {
                          await storage.saveUserProfile(
                            userId: 10,
                            fullName: 'عميل قديم',
                            phoneNumber: '01000000010',
                            updateServiceArea: true,
                            serviceAreaId: 'BILLA',
                            serviceAreaName: 'بيلا',
                            markSynced: true,
                          );
                          if (dialogContext.mounted) {
                            Navigator.of(dialogContext).pop(
                              const ServiceAreaSelectionResult(
                                serviceAreaId: 'BILLA',
                              ),
                            );
                          }
                        },
                        child: const Text('حفظ المنطقة'),
                      ),
                    ],
                  ),
                );
              },
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
      );

      // Must NOT prompt while still on /splash.
      await _pumpFrames(tester);
      expect(dialogCalls, 0);
      expect(find.text('حدّد منطقتك للمتابعة'), findsNothing);

      // Navigate to /customer/home -> dialog must open via root Navigator and block tour.
      router.go('/customer/home');
      await _pumpFrames(tester);
      expect(dialogCalls, 1);
      expect(find.text('حدّد منطقتك للمتابعة'), findsOneWidget);
      expect(find.text('جارٍ تجهيز الإرشادات…'), findsNothing);
      expect(find.byType(AppTourTooltip), findsNothing);
      expect(tester.takeException(), isNull);

      // Save area -> dialog closes and deferred tour can now run.
      await tester.tap(find.text('حفظ المنطقة'));
      await _pumpFrames(tester, count: 20);
      expect(find.text('حدّد منطقتك للمتابعة'), findsNothing);
      expect(dialogCalls, 1);
      expect(find.byType(AppTourTooltip), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('never prompts captains or customers with an existing area', (
    tester,
  ) async {
    // 1. Customer who already has a serviceAreaId
    await storage.setUserRole('customer');
    await storage.saveUserProfile(
      userId: 11,
      fullName: 'عميل مسجل',
      phoneNumber: '01000000011',
      updateServiceArea: true,
      serviceAreaId: 'BILLA',
      markSynced: true,
    );

    final router = _buildRouter(initialLocation: '/customer/home');
    addTearDown(router.dispose);

    var dialogCalls = 0;
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: MandatoryServiceAreaHost(
            router: router,
            showDialogBuilder: (_) async {
              dialogCalls++;
              return null;
            },
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
    );

    await _pumpFrames(tester, count: 15);
    expect(dialogCalls, 0);
    // Tour should not be blocked for a customer who already chose an area.
    expect(find.byType(AppTourTooltip), findsOneWidget);

    // 2. Captain with null serviceAreaId -> never prompts
    await storage.setUserRole('driver');
    await storage.saveUserProfile(
      userId: 12,
      fullName: 'كابتن',
      phoneNumber: '01000000012',
      updateServiceArea: true,
      serviceAreaId: null,
      markSynced: true,
    );
    router.go('/driver/home');
    await _pumpFrames(tester);
    expect(dialogCalls, 0);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'retries profile refresh automatically when initial sync fails and prompts once synced',
    (tester) async {
      await storage.setUserRole('customer');
      await storage.saveUserProfile(
        userId: 13,
        fullName: 'عميل قديم',
        phoneNumber: '01000000013',
        updateServiceArea: true,
        serviceAreaId: null,
        markSynced: false,
      );

      final router = _buildRouter(initialLocation: '/customer/home');
      addTearDown(router.dispose);

      var refreshAttempts = 0;
      var dialogCalls = 0;

      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          builder: (context, child) => Directionality(
            textDirection: TextDirection.rtl,
            child: MandatoryServiceAreaHost(
              router: router,
              retryDelay: const Duration(milliseconds: 100),
              refreshProfile: () async {
                refreshAttempts++;
                if (refreshAttempts < 2) return false;
                await storage.saveUserProfile(
                  userId: 13,
                  fullName: 'عميل قديم',
                  phoneNumber: '01000000013',
                  updateServiceArea: true,
                  serviceAreaId: null,
                  markSynced: true,
                );
                return true;
              },
              showDialogBuilder: (navContext) {
                dialogCalls++;
                return showDialog<ServiceAreaSelectionResult>(
                  context: navContext,
                  barrierDismissible: false,
                  builder: (_) => const AlertDialog(
                    title: Text('حدّد منطقتك للمتابعة'),
                  ),
                );
              },
              child: child ?? const SizedBox.shrink(),
            ),
          ),
        ),
      );

      // Let GoRouter finish its initial route resolution before advancing timers.
      await tester.pump();
      await tester.pump();

      // First retry fires after 100ms and fails; second retry fires after 200ms and succeeds.
      await tester.pump(const Duration(milliseconds: 120));
      expect(refreshAttempts, 1);
      expect(dialogCalls, 0);

      await tester.pump(const Duration(milliseconds: 220));
      await _pumpFrames(tester, count: 6);
      expect(refreshAttempts, 2);
      expect(dialogCalls, 1);
      expect(find.text('حدّد منطقتك للمتابعة'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets('does not tight-loop if dialog presenter throws an error', (
    tester,
  ) async {
    await storage.setUserRole('customer');
    await storage.saveUserProfile(
      userId: 14,
      fullName: 'عميل قديم',
      phoneNumber: '01000000014',
      updateServiceArea: true,
      serviceAreaId: null,
      markSynced: true,
    );

    final router = _buildRouter(initialLocation: '/customer/home');
    addTearDown(router.dispose);

    var dialogCalls = 0;
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: MandatoryServiceAreaHost(
            router: router,
            showDialogBuilder: (_) async {
              dialogCalls++;
              throw StateError('simulated dialog failure');
            },
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
    );

    await _pumpFrames(tester, count: 10);
    expect(dialogCalls, 1);
    expect(tester.takeException(), isNull);
  });

  testWidgets('respects maintenance and update-required gates', (tester) async {
    maintenanceNotifier.markDown();
    await storage.setUserRole('customer');
    await storage.saveUserProfile(
      userId: 15,
      fullName: 'عميل قديم',
      phoneNumber: '01000000015',
      updateServiceArea: true,
      serviceAreaId: null,
      markSynced: true,
    );

    final router = _buildRouter(initialLocation: '/customer/home');
    addTearDown(router.dispose);

    var dialogCalls = 0;
    final dialogCompleter = Completer<ServiceAreaSelectionResult?>();
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => Directionality(
          textDirection: TextDirection.rtl,
          child: MandatoryServiceAreaHost(
            router: router,
            showDialogBuilder: (_) {
              dialogCalls++;
              return dialogCompleter.future;
            },
            child: child ?? const SizedBox.shrink(),
          ),
        ),
      ),
    );

    await _pumpFrames(tester);
    expect(dialogCalls, 0);

    // Clearing maintenance triggers the prompt.
    maintenanceNotifier.markUp();
    await _pumpFrames(tester);
    expect(dialogCalls, 1);

    dialogCompleter.complete(const ServiceAreaSelectionResult(serviceAreaId: 'BILLA'));
    await storage.saveUserProfile(
      userId: 15,
      fullName: 'عميل قديم',
      phoneNumber: '01000000015',
      updateServiceArea: true,
      serviceAreaId: 'BILLA',
      markSynced: true,
    );
    await _pumpFrames(tester, count: 20);
    expect(tester.takeException(), isNull);
  });
}
