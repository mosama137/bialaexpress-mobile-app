import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/api_client.dart';
import 'package:tawseel/core/network/api_endpoints.dart';
import 'package:tawseel/core/services/app_rating_service.dart';
import 'package:tawseel/core/services/app_tour_service.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/services/user_profile_service.dart';
import 'package:tawseel/core/widgets/app_loading_indicator.dart';
import 'package:tawseel/features/auth/domain/usecases/delete_account_usecase.dart';
import 'package:tawseel/features/customer_profile/presentation/cubit/profile_cubit.dart';
import 'package:tawseel/features/customer_profile/presentation/cubit/profile_state.dart';
import 'package:tawseel/features/customer_profile/presentation/views/profile_screen.dart';

class _ApiClient extends Mock implements ApiClient {}

class _Dio extends Mock implements Dio {}

class _ProfileService extends Mock implements UserProfileService {}

class _DeleteAccount extends Mock implements DeleteAccountUseCase {}

class _NoNetwork extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => throw StateError(
    'Profile widget tests must not open network connections',
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  late _ApiClient api;
  late ProfileCubit cubit;
  late GoRouter router;
  late Completer<void> logout;
  HttpOverrides? previousHttpOverrides;
  final button = find.byWidgetPredicate((widget) => widget is OutlinedButton);

  Future<void> showProfile(
    WidgetTester tester, {
    Size size = const Size(390, 844),
    double textScale = 1,
    double keyboardInset = 0,
    String name = 'Customer fixture',
    String address = 'Fixture address',
  }) async {
    previousHttpOverrides = HttpOverrides.current;
    HttpOverrides.global = _NoNetwork();
    SharedPreferences.setMockInitialValues({
      'user_role': 'customer',
      'user_id': 1,
      'user_full_name': name,
      'user_phone_number': 'fixture-phone',
      'user_address': address,
    });
    final prefs = await SharedPreferences.getInstance();
    final storage = StorageService(prefs);
    final tours = AppTourService(prefs);
    await tours.markCompleted('profile_screen_tour');
    api = _ApiClient();
    final dio = _Dio();
    final profile = _ProfileService();
    logout = Completer<void>();
    when(() => api.dio).thenReturn(dio);
    when(() => api.logout()).thenAnswer((_) => logout.future);
    when(() => dio.get(ApiEndpoints.customerService)).thenAnswer(
      (_) async => Response(
        requestOptions: RequestOptions(path: ApiEndpoints.customerService),
        data: {
          'data': {'phone': 'fixture-support'},
        },
      ),
    );
    when(() => profile.refresh()).thenAnswer((_) async => false);
    getIt.registerSingleton<ApiClient>(api);
    getIt.registerSingleton<StorageService>(storage);
    getIt.registerSingleton<AppRatingService>(AppRatingService(prefs));
    getIt.registerSingleton<AppTourService>(tours);
    cubit = ProfileCubit(storage, api, _DeleteAccount(), profile);
    await cubit.loadProfile();
    router = GoRouter(
      initialLocation: '/profile',
      routes: [
        GoRoute(
          path: '/profile',
          builder: (_, _) => BlocProvider.value(
            value: cubit,
            child: const Scaffold(body: ProfileScreen()),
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
    await tester.pump(const Duration(seconds: 2));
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
    testWidgets(
      'profile loading, long content and logout fit $size at scale 2',
      (tester) async {
        await showProfile(
          tester,
          size: size,
          textScale: 2,
          name: 'اسم عميل طويل لاختبار عرض جميع الكلمات دون اقتطاع',
          address:
              'عنوان طويل للاختبار في شارع رئيسي بجوار مبنى كبير وله مدخل جانبي',
        );
        expect(tester.takeException(), isNull);
        expect(tester.getSize(button).height, greaterThanOrEqualTo(52));
        await tester.tap(button);
        await tester.pump();
        expect(tester.takeException(), isNull);
        expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
        await tester.ensureVisible(find.text('حذف الحساب'));
        await tester.pump();
        expect(tester.takeException(), isNull);
        logout.complete();
        await tester.pumpAndSettle();
      },
    );
  }

  testWidgets(
    'logout keeps the profile visible with a disabled spinner button',
    (tester) async {
      await showProfile(tester);
      expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
      expect(find.byType(AppLoadingIndicator), findsNothing);

      await tester.tap(button);
      await tester.pump();

      expect(cubit.state, isA<ProfileLoaded>());
      expect(find.text('Customer fixture'), findsWidgets);
      expect(tester.widget<OutlinedButton>(button).onPressed, isNull);
      expect(
        find.descendant(of: button, matching: find.byType(AppLoadingIndicator)),
        findsOneWidget,
      );
      expect(router.routeInformationProvider.value.uri.path, '/profile');
      await tester.tap(button);
      await tester.pump();
      verify(() => api.logout()).called(1);

      logout.complete();
      await tester.pumpAndSettle();

      expect(router.routeInformationProvider.value.uri.path, '/login');
      expect(find.text('Login fixture'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'profile name editor remains reachable above the keyboard at scale 2',
    (tester) async {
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
    },
  );

  testWidgets('profile links the privacy policy and drops the tour row', (
    tester,
  ) async {
    await showProfile(tester);

    expect(find.text('سياسة الخصوصية'), findsOneWidget);
    expect(find.text('إعادة الجولة التعريفية'), findsNothing);
    expect(find.byTooltip('تعديل الاسم'), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('profile opens the Facebook page', (tester) async {
    const channel = MethodChannel('plugins.flutter.io/url_launcher');
    final launches = <MethodCall>[];
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          launches.add(call);
          return true;
        });
    addTearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, null);
    });

    await showProfile(tester);

    expect(find.text('تابعنا على صفحتنا'), findsOneWidget);
    expect(find.text('تابعنا لتلقي أحدث العروض والخصومات'), findsOneWidget);

    await tester.ensureVisible(find.text('تابعنا على صفحتنا'));
    await tester.tap(find.text('تابعنا على صفحتنا'));
    await tester.pumpAndSettle();

    expect(launches, hasLength(1));
    expect(launches.single.method, 'launch');
    expect(
      launches.single.arguments['url'],
      'https://www.facebook.com/bialaexpress',
    );
    expect(launches.single.arguments['useWebView'], isFalse);
    expect(find.byType(SnackBar), findsNothing);
    expect(tester.takeException(), isNull);
  });

  testWidgets('finishing logout after the profile is disposed is safe', (
    tester,
  ) async {
    await showProfile(tester);
    await tester.tap(button);
    await tester.pump();
    await tester.pumpWidget(const SizedBox.shrink());

    logout.complete();
    await tester.pump();

    expect(tester.takeException(), isNull);
    verify(() => api.logout()).called(1);
  });
}
