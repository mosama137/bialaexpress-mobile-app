import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/api_client.dart';
import 'package:tawseel/core/services/app_rating_service.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/services/user_profile_service.dart';
import 'package:tawseel/core/widgets/app_loading_indicator.dart';
import 'package:tawseel/features/driver_profile/presentation/cubit/driver_profile_cubit.dart';
import 'package:tawseel/features/driver_profile/presentation/views/driver_profile_screen.dart';

class _ApiClient extends Mock implements ApiClient {}

class _ProfileService extends Mock implements UserProfileService {}

class _NoNetwork extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => throw StateError(
    'Driver profile widget tests must not open network connections',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _ApiClient api;
  late DriverProfileCubit cubit;
  late GoRouter router;
  late Completer<void> logout;
  HttpOverrides? previousHttpOverrides;
  final button = find.byWidgetPredicate((widget) => widget is OutlinedButton);

  Future<void> showProfile(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    double keyboardInset = 0,
    String name = 'Captain fixture',
    String address = 'Fixture address',
  }) async {
    previousHttpOverrides = HttpOverrides.current;
    HttpOverrides.global = _NoNetwork();
    SharedPreferences.setMockInitialValues({
      'user_role': 'driver',
      'user_id': 1,
      'user_full_name': name,
      'user_phone_number': 'fixture-phone',
      'user_address': address,
    });
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    api = _ApiClient();
    final profile = _ProfileService();
    logout = Completer<void>();
    when(() => api.logout()).thenAnswer((_) => logout.future);
    when(() => profile.refresh()).thenAnswer((_) async => false);
    getIt.registerSingleton<ApiClient>(api);
    getIt.registerSingleton<StorageService>(storage);
    getIt.registerSingleton<AppRatingService>(AppRatingService(prefs));
    cubit = DriverProfileCubit(storage, api, profile);
    await cubit.loadProfile();
    router = GoRouter(
      initialLocation: '/driver/profile',
      routes: [
        GoRoute(
          path: '/driver/profile',
          builder: (_, _) => BlocProvider.value(
            value: cubit,
            child: const Scaffold(body: DriverProfileScreen()),
          ),
        ),
        GoRoute(
          path: '/login',
          builder: (_, _) => const Scaffold(body: Text('Login fixture')),
        ),
      ],
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    await tester.pumpWidget(
      MaterialApp.router(
        routerConfig: router,
        builder: (context, child) => MediaQuery(
          data: MediaQuery.of(context).copyWith(
            textScaler: TextScaler.linear(textScale),
            viewInsets: EdgeInsets.only(bottom: keyboardInset),
          ),
          child: child!,
        ),
      ),
    );
    expect(tester.takeException(), isNull);
    await tester.pumpAndSettle();
    await tester.ensureVisible(button);
    await tester.pumpAndSettle();
  }

  tearDown(() async {
    router.dispose();
    await cubit.close();
    await getIt.reset();
    HttpOverrides.global = previousHttpOverrides;
  });

  for (final size in [
    const Size(320, 568),
    const Size(640, 320),
    const Size(1024, 768),
  ]) {
    testWidgets('captain profile fits $size at scale 2', (tester) async {
      await showProfile(
        tester,
        size: size,
        textScale: 2,
        name: 'اسم كابتن طويل لاختبار عرض جميع الكلمات دون اقتطاع',
        address: 'عنوان طويل للاختبار في شارع رئيسي بجوار مبنى كبير',
      );
      expect(tester.takeException(), isNull);
      expect(tester.getSize(button).height, greaterThanOrEqualTo(52));
      expect(find.text('قيّم التطبيق'), findsOneWidget);
      expect(find.text('خدمة العملاء'), findsNothing);
      expect(find.text('حذف الحساب'), findsNothing);
    });
  }

  testWidgets('captain logout navigates to login with a disabled spinner', (
    tester,
  ) async {
    await showProfile(tester);
    expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
    expect(find.byType(AppLoadingIndicator), findsNothing);

    await tester.tap(button);
    await tester.pump();

    expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
    expect(
      find.descendant(of: button, matching: find.byType(AppLoadingIndicator)),
      findsOneWidget,
    );
    expect(router.routeInformationProvider.value.uri.path, '/driver/profile');

    logout.complete();
    await tester.pumpAndSettle();

    expect(router.routeInformationProvider.value.uri.path, '/login');
    expect(find.text('Login fixture'), findsOneWidget);
    expect(tester.takeException(), isNull);
  });

  testWidgets('captain name editor remains reachable above the keyboard', (
    tester,
  ) async {
    await showProfile(
      tester,
      size: const Size(320, 568),
      textScale: 2,
      keyboardInset: 260,
    );
    await tester.ensureVisible(find.byIcon(Icons.person_outline_rounded));
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.person_outline_rounded));
    await tester.pumpAndSettle();
    expect(find.byType(TextField), findsOneWidget);
    expect(tester.takeException(), isNull);
    await tester.ensureVisible(find.text('إلغاء'));
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  });
}
