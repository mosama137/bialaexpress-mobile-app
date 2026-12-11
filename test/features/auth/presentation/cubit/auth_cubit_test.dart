import 'dart:async';
import 'package:clock/clock.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/fcm_service.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/storage/token_storage.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/core/widgets/app_input_decoration.dart';
import 'package:tawseel/features/auth/domain/entities/auth_user.dart';
import 'package:tawseel/features/auth/domain/entities/otp_result.dart';
import 'package:tawseel/features/auth/domain/repositories/auth_repository.dart';
import 'package:tawseel/features/auth/domain/usecases/complete_registration_usecase.dart';
import 'package:tawseel/features/auth/domain/usecases/request_otp_usecase.dart';
import 'package:tawseel/features/auth/domain/usecases/verify_otp_usecase.dart';
import 'package:tawseel/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:tawseel/features/auth/presentation/cubit/auth_state.dart';
import 'package:tawseel/features/auth/presentation/views/login_screen.dart';
import 'package:tawseel/features/driver_home/domain/usecases/update_status_usecase.dart';

class MockRepository extends Mock implements AuthRepository {}

class MockTokens extends Mock implements TokenStorage {}

class MockFcm extends Mock implements FcmService {}

class MockStatus extends Mock implements UpdateStatusUseCase {}

AuthUser user(String role, {String? address}) => AuthUser(
  userId: 1,
  token: 'access',
  refreshToken: 'refresh',
  fullName: 'Test',
  phoneNumber: '01000000000',
  address: address,
  role: role,
  fcmToken: '',
  isActive: true,
  isVerified: true,
);

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'Cairo',
    )..addFont(rootBundle.load('assets/fonts/Cairo-Variable.ttf'))).load();
  });
  late MockRepository repository;
  late MockTokens tokens;
  late StorageService storage;
  late AuthCubit cubit;
  late MockFcm fcm;
  late MockStatus status;
  setUp(() async {
    await getIt.reset();
    SharedPreferences.setMockInitialValues({});
    storage = StorageService(await SharedPreferences.getInstance());
    repository = MockRepository();
    tokens = MockTokens();
    fcm = MockFcm();
    status = MockStatus();
    when(
      () => repository.requestOtp(any()),
    ).thenAnswer((_) async => const Success(null));
    when(
      () => tokens.saveTokens(
        accessToken: any(named: 'accessToken'),
        refreshToken: any(named: 'refreshToken'),
      ),
    ).thenAnswer((_) async {});
    when(() => fcm.syncTokenWithBackend()).thenAnswer((_) async {});
    when(() => status.call(false)).thenAnswer((_) async => const Success(null));
    getIt.registerSingleton<FcmService>(fcm);
    getIt.registerSingleton<UpdateStatusUseCase>(status);
    cubit = AuthCubit(
      CompleteRegistrationUseCase(repository),
      VerifyOtpUseCase(repository),
      RequestOtpUseCase(repository),
      tokens,
      storage,
    );
  });
  tearDown(() async {
    if (!cubit.isClosed) await cubit.close();
    await getIt.reset();
  });

  for (final role in ['USER', 'CAPTAIN']) {
    test(
      '$role HOME stores real identity, accepts null address and syncs FCM',
      () async {
        when(
          () => repository.verifyOtp(any(), any()),
        ).thenAnswer((_) async => Success(OtpSession(user(role))));
        await cubit.requestOtp('01000000000');
        await cubit.verifyOtp('123456');
        expect(
          cubit.state,
          role == 'USER'
              ? isA<AuthenticatedAsCustomer>()
              : isA<AuthenticatedAsDriver>(),
        );
        expect(storage.getUserRole(), role == 'USER' ? 'customer' : 'driver');
        expect(storage.getFullName(), 'Test');
        expect(storage.getAddress(), isNull);
        verify(
          () =>
              tokens.saveTokens(accessToken: 'access', refreshToken: 'refresh'),
        ).called(1);
        verify(() => fcm.syncTokenWithBackend()).called(1);
        if (role == 'CAPTAIN') verify(() => status.call(false)).called(1);
      },
    );
  }

  for (final resetFails in [false, true]) {
    test('captain login waits for status reset before publishing driver role '
        '(reset fails: $resetFails)', () async {
      final reset = Completer<Result<void>>();
      final resetRequested = Completer<void>();
      when(
        () => repository.verifyOtp(any(), any()),
      ).thenAnswer((_) async => Success(OtpSession(user('CAPTAIN'))));
      when(() => status.call(false)).thenAnswer((_) {
        resetRequested.complete();
        return reset.future;
      });
      final states = <AuthState>[];
      final subscription = cubit.stream.listen(states.add);
      addTearDown(subscription.cancel);
      await cubit.requestOtp('01000000000');
      final login = cubit.verifyOtp('123456');
      await resetRequested.future;

      expect(storage.getUserRole(), isNull);
      expect(cubit.state, isNot(isA<AuthenticatedAsDriver>()));
      expect(states.whereType<AuthenticatedAsDriver>(), isEmpty);
      verify(
        () => tokens.saveTokens(accessToken: 'access', refreshToken: 'refresh'),
      ).called(1);
      verifyNever(() => fcm.syncTokenWithBackend());

      reset.complete(
        resetFails ? const Failure('timeout') : const Success(null),
      );
      await login;

      expect(storage.getUserRole(), 'driver');
      expect(cubit.state, isA<AuthenticatedAsDriver>());
      verify(() => status.call(false)).called(1);
      verify(() => fcm.syncTokenWithBackend()).called(1);
    });
  }

  test(
    'status reset cannot restore a session invalidated by its response',
    () async {
      final reset = Completer<Result<void>>();
      final requested = Completer<void>();
      when(
        () => repository.verifyOtp(any(), any()),
      ).thenAnswer((_) async => Success(OtpSession(user('CAPTAIN'))));
      when(() => status.call(false)).thenAnswer((_) {
        requested.complete();
        return reset.future;
      });
      await cubit.requestOtp('01000000000');
      final login = cubit.verifyOtp('123456');
      await requested.future;
      storage.beginLogout();
      await storage.clearSession();
      storage.endLogout();
      reset.complete(const Failure('ACCOUNT_DISABLED'));
      await login;
      expect(storage.getUserRole(), isNull);
      expect(storage.getUserId(), isNull);
      expect(cubit.state, isNot(isA<AuthenticatedAsDriver>()));
      verifyNever(() => fcm.syncTokenWithBackend());
    },
  );

  test('unknown phone has no session before completing profile', () async {
    when(() => repository.verifyOtp(any(), any())).thenAnswer(
      (_) async => const Success(OtpCompleteProfile('registration')),
    );
    when(
      () => repository.completeRegistration('registration', 'Name', 'Address'),
    ).thenAnswer((_) async => Success(user('USER', address: 'Address')));
    await cubit.requestOtp('01000000000');
    await cubit.verifyOtp('123456');
    expect(cubit.state, isA<CompleteProfileRequired>());
    expect(storage.getUserRole(), isNull);
    verifyZeroInteractions(tokens);
    await cubit.completeProfile('  Name  ', ' Address ');
    expect(cubit.state, isA<AuthenticatedAsCustomer>());
    expect(storage.getAddress(), 'Address');
    expect(cubit.needsProfile, isFalse);
  });

  test('expired credential clears flow and allows restart', () async {
    when(
      () => repository.verifyOtp(any(), any()),
    ).thenAnswer((_) async => const Success(OtpCompleteProfile('expired')));
    when(() => repository.completeRegistration(any(), any(), any())).thenAnswer(
      (_) async => const Failure('expired', code: 'REGISTRATION_TOKEN_EXPIRED'),
    );
    await cubit.requestOtp('01000000000');
    await cubit.verifyOtp('123456');
    await cubit.completeProfile('Name', 'Address');
    expect(cubit.needsProfile, isFalse);
    expect(cubit.phoneNumber, isNull);
    expect(storage.getUserRole(), isNull);
    verifyZeroInteractions(tokens);
    await cubit.requestOtp('01100000000');
    expect(cubit.phoneNumber, '01100000000');
  });

  test('validates phone, six-digit OTP, name and address boundaries', () async {
    await cubit.requestOtp('123');
    verifyNever(() => repository.requestOtp(any()));
    await cubit.requestOtp('01000000000');
    await cubit.verifyOtp('123');
    verifyNever(() => repository.verifyOtp(any(), any()));
    when(
      () => repository.verifyOtp(any(), any()),
    ).thenAnswer((_) async => const Success(OtpCompleteProfile('token')));
    await cubit.verifyOtp('123456');
    await cubit.completeProfile(' ', 'Address');
    await cubit.completeProfile('a' * 51, 'Address');
    await cubit.completeProfile('Name', ' ');
    await cubit.completeProfile('Name', 'a' * 256);
    verifyNever(() => repository.completeRegistration(any(), any(), any()));
    final address = 'ع' * 255;
    when(
      () => repository.completeRegistration('token', 'Name', address),
    ).thenAnswer((_) async => Success(user('USER', address: address)));
    await cubit.completeProfile('Name', address);
    expect(cubit.state, isA<AuthenticatedAsCustomer>());
    expect(storage.getAddress(), address);
  });

  test(
    'cooldown is 30 minutes globally and survives changing phone',
    () async {
      var now = DateTime.utc(2026);
      await withClock(Clock(() => now), () async {
        when(() => repository.requestOtp('01000000000')).thenAnswer(
          (_) async => const Failure('wait', retryAfterSeconds: 180),
        );
        await cubit.requestOtp('01000000000');
        expect(cubit.otpRetryAt, now.add(const Duration(seconds: 180)));
        cubit.restart();
        // A different number must still wait: no new provider call and the
        // shared 30-minute deadline applies.
        await cubit.requestOtp('01100000000');
        verifyNever(() => repository.requestOtp('01100000000'));
        expect(cubit.otpRetryAt, now.add(const Duration(minutes: 30)));
        cubit.restart();
        await cubit.requestOtp('01000000000');
        now = now.add(const Duration(seconds: 181));
        await cubit.requestOtp('01000000000');
        verifyNever(() => repository.requestOtp('01100000000'));
        now = now.add(const Duration(seconds: 1620));
        await cubit.requestOtp('01000000000');
        verify(() => repository.requestOtp('01000000000')).called(2);
      });
    },
  );

  test(
    'transient network failure on requestOtp does not impose a 30-minute lockout',
    () async {
      var now = DateTime.utc(2026);
      await withClock(Clock(() => now), () async {
        when(() => repository.requestOtp('01000000000')).thenAnswer(
          (_) async => const Failure('تعذر الاتصال بالإنترنت'),
        );
        await cubit.requestOtp('01000000000');
        expect(cubit.state, isA<OtpSendError>());
        expect(cubit.otpRetryAt, isNull);

        when(() => repository.requestOtp('01000000000')).thenAnswer(
          (_) async => const Success(null),
        );
        await cubit.requestOtp('01000000000');
        expect(cubit.state, isA<OtpSent>());
        verify(() => repository.requestOtp('01000000000')).called(2);
      });
    },
  );

  test(
    'in-flight request suppresses duplicate taps and late closed emissions',
    () async {
      final pending = Completer<Result<void>>();
      when(
        () => repository.requestOtp(any()),
      ).thenAnswer((_) => pending.future);
      final request = cubit.requestOtp('01000000000');
      await cubit.requestOtp('01000000000');
      verify(() => repository.requestOtp(any())).called(1);
      await cubit.close();
      pending.complete(const Success(null));
      await request;
    },
  );

  for (final code in [
    'OTP_EXPIRED',
    'OTP_ALREADY_USED',
    'OTP_ATTEMPTS_EXCEEDED',
  ]) {
    test(
      '$code retains verify metadata and requires resend after server cooldown',
      () async {
        var now = DateTime.utc(2026);
        await withClock(Clock(() => now), () async {
          when(() => repository.verifyOtp(any(), any())).thenAnswer(
            (_) async => Failure(
              'أعد إرسال رمز جديد',
              code: code,
              retryAfterSeconds: 180,
            ),
          );
          await cubit.requestOtp('01000000000');
          await cubit.verifyOtp('123456');
          final state = cubit.state as OtpVerifyError;
          expect(state.code, code);
          expect(state.retryAfterSeconds, 180);
          expect(state.message, 'أعد إرسال رمز جديد');
          expect(cubit.otpRetryAt, now.add(const Duration(seconds: 180)));
          expect(cubit.needsOtpResend, isTrue);
          await cubit.verifyOtp('654321');
          verify(() => repository.verifyOtp(any(), any())).called(1);
          // The initial successful request sets a global 30-minute cooldown,
          // so resending is still blocked after the shorter server window.
          await cubit.requestOtp('01000000000');
          expect(cubit.needsOtpResend, isTrue);
          now = now.add(const Duration(seconds: 181));
          await cubit.requestOtp('01000000000');
          expect(cubit.needsOtpResend, isTrue);
          now = now.add(const Duration(seconds: 1620));
          await cubit.requestOtp('01000000000');
          verify(() => repository.requestOtp(any())).called(2);
          expect(cubit.needsOtpResend, isFalse);
          expect(cubit.state, isA<OtpSent>());
          expect(storage.getUserRole(), isNull);
          verifyZeroInteractions(tokens);
        });
      },
    );
  }

  test('verify keeps account restriction distinct from a spent OTP', () async {
    when(() => repository.verifyOtp(any(), any())).thenAnswer(
      (_) async => const Failure(
        'الحساب موقوف، تواصل مع الدعم',
        code: 'ACCOUNT_DISABLED',
      ),
    );
    await cubit.requestOtp('01000000000');
    await cubit.verifyOtp('123456');
    expect((cubit.state as OtpVerifyError).code, 'ACCOUNT_DISABLED');
    expect(cubit.needsOtpResend, isFalse);
    expect(storage.getUserRole(), isNull);
  });

  for (final role in ['ADMIN', 'SUBADMIN', 'UNKNOWN']) {
    test('rejects $role without persisting session', () async {
      when(
        () => repository.verifyOtp(any(), any()),
      ).thenAnswer((_) async => Success(OtpSession(user(role))));
      await cubit.requestOtp('01000000000');
      await cubit.verifyOtp('123456');
      expect(cubit.state, isA<AuthError>());
      verifyZeroInteractions(tokens);
    });
  }

  testWidgets('phone-only entry, SMS OTP, consent, then customer home', (
    tester,
  ) async {
    getIt.registerFactory<AuthCubit>(() => cubit);
    final completion = Completer<Result<AuthUser>>();
    when(() => repository.verifyOtp(any(), any())).thenAnswer(
      (_) async => const Success(OtpCompleteProfile('registration')),
    );
    when(
      () => repository.completeRegistration(any(), any(), any()),
    ).thenAnswer((_) => completion.future);
    final router = GoRouter(
      initialLocation: '/login',
      routes: [
        GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
        GoRoute(
          path: '/customer',
          builder: (_, _) => const Scaffold(body: Text('Customer home')),
        ),
      ],
    );
    addTearDown(router.dispose);
    await tester.pumpWidget(MaterialApp.router(routerConfig: router));
    expect(find.byType(TextField), findsOneWidget);
    expect(find.text('متابعة'), findsOneWidget);
    await tester.enterText(find.byType(TextField), '01000000000');
    await tester.tap(find.text('متابعة'));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
    expect(find.text('تأكيد رقم الهاتف'), findsOneWidget);
    await tester.tap(find.text('تعديل الرقم'));
    await tester.pumpAndSettle();
    verifyNever(() => repository.requestOtp(any()));
    await tester.tap(find.text('متابعة'));
    await tester.pumpAndSettle();
    await tester.tap(find.text('إرسال الرمز'));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
    expect(find.textContaining('VERIFYX'), findsOneWidget);
    await tester.enterText(find.byType(TextField).first, '123456');
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
    expect(find.text('إنشاء حساب جديد'), findsOneWidget);
    await tester.enterText(find.byType(TextField).at(0), 'Name');
    await tester.enterText(find.byType(TextField).at(1), 'Address');
    await tester.ensureVisible(find.text('متابعة'));
    await tester.tap(find.text('متابعة'));
    await tester.pump();
    verifyNever(() => repository.completeRegistration(any(), any(), any()));
    await tester.tap(find.byType(Checkbox));
    await tester.pump();
    await tester.tap(find.text('متابعة'));
    await tester.pump();
    expect(
      tester.widget<ElevatedButton>(find.byType(ElevatedButton)).onPressed,
      isNull,
    );
    expect(
      tester.widget<TextField>(find.byType(TextField).first).enabled,
      isFalse,
    );
    expect(storage.getUserRole(), isNull);
    completion.complete(Success(user('USER', address: 'Address')));
    await tester.pumpAndSettle(
      const Duration(milliseconds: 100),
      EnginePhase.sendSemanticsUpdate,
      const Duration(seconds: 3),
    );
    expect(find.text('Customer home'), findsOneWidget);
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  for (final scenario in [
    (size: const Size(320, 568), scale: 1.0, keyboard: 280.0),
    (size: const Size(320, 568), scale: 2.0, keyboard: 280.0),
    (size: const Size(360, 640), scale: 1.3, keyboard: 300.0),
    (size: const Size(430, 932), scale: 1.0, keyboard: 350.0),
    (size: const Size(640, 360), scale: 2.0, keyboard: 160.0),
    (size: const Size(768, 1024), scale: 2.0, keyboard: 0.0),
    (size: const Size(1024, 768), scale: 1.0, keyboard: 0.0),
  ]) {
    testWidgets('auth flow fits ${scenario.size} at scale ${scenario.scale}', (
      tester,
    ) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = scenario.size;
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      getIt.registerFactory<AuthCubit>(() => cubit);
      when(() => repository.verifyOtp(any(), any())).thenAnswer(
        (_) async => const Success(OtpCompleteProfile('registration')),
      );
      when(
        () => repository.completeRegistration(any(), any(), any()),
      ).thenAnswer((_) async => Success(user('USER', address: 'عنوان جديد')));
      final router = GoRouter(
        initialLocation: '/login',
        routes: [
          GoRoute(path: '/login', builder: (_, _) => const LoginScreen()),
          GoRoute(
            path: '/customer',
            builder: (_, _) => const Scaffold(body: Text('Customer home')),
          ),
        ],
      );
      addTearDown(router.dispose);
      await tester.pumpWidget(
        MaterialApp.router(
          routerConfig: router,
          theme: AppTheme.lightTheme,
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          builder: (context, child) => MediaQuery(
            data: MediaQuery.of(context).copyWith(
              textScaler: TextScaler.linear(scenario.scale),
              padding: const EdgeInsets.only(top: 24, bottom: 20),
              viewInsets: EdgeInsets.only(bottom: scenario.keyboard),
            ),
            child: child!,
          ),
        ),
      );
      await tester.pumpAndSettle();
      final phone = tester.widget<TextField>(find.byType(TextField));
      expect(phone.decoration, appInputDecoration('رقم الهاتف'));
      expect(phone.textDirection, TextDirection.ltr);
      expect(
        tester.getSize(find.byType(TextField)).width,
        lessThanOrEqualTo(480),
      );
      await tester.ensureVisible(find.byType(TextField));
      await tester.enterText(find.byType(TextField), '01000000000');
      await tester.ensureVisible(find.text('متابعة'));
      await tester.pumpAndSettle();
      expect(find.text('متابعة').hitTestable(), findsOneWidget);
      await tester.tap(find.text('متابعة'));
      await tester.pumpAndSettle();
      expect(find.text('إرسال الرمز'), findsOneWidget);
      await tester.tap(find.text('إرسال الرمز'));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(TextField), findsNWidgets(6));
      for (final field in find.byType(TextField).evaluate()) {
        final size = tester.getSize(find.byWidget(field.widget));
        expect(size.width, greaterThanOrEqualTo(48));
        expect(size.height, greaterThanOrEqualTo(48));
      }
      await tester.ensureVisible(find.byType(TextField).first);
      await tester.enterText(find.byType(TextField).first, '123456');
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.text('إنشاء حساب جديد'), findsOneWidget);
      for (var i = 0; i < 2; i++) {
        final field = tester.widget<TextField>(find.byType(TextField).at(i));
        expect(field.maxLength, 50);
        expect(
          field.decoration,
          appInputDecoration(
            i == 0 ? 'الاسم بالكامل' : 'العنوان',
          ).copyWith(counterText: ''),
        );
        expect(
          tester.getSize(find.byType(TextField).at(i)).width,
          lessThanOrEqualTo(480),
        );
      }
      await tester.ensureVisible(find.byType(TextField).first);
      await tester.enterText(find.byType(TextField).first, 'اسم جديد');
      await tester.ensureVisible(find.byType(TextField).last);
      await tester.enterText(find.byType(TextField).last, 'ع' * 51);
      expect(
        tester
            .widget<TextField>(find.byType(TextField).last)
            .controller!
            .text
            .length,
        50,
      );
      await tester.enterText(find.byType(TextField).last, 'عنوان جديد');
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text('سياسة الخصوصية'));
      await tester.pumpAndSettle();
      expect(find.text('سياسة الخصوصية').hitTestable(), findsOneWidget);
      await tester.ensureVisible(find.byType(Checkbox));
      await tester.pumpAndSettle();
      await tester.tap(find.byType(Checkbox));
      await tester.pump();
      await tester.ensureVisible(find.text('متابعة'));
      await tester.pumpAndSettle();
      expect(find.text('متابعة').hitTestable(), findsOneWidget);
      await tester.tap(find.text('متابعة'));
      await tester.pumpAndSettle();
      expect(find.text('Customer home'), findsOneWidget);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });
  }
}
