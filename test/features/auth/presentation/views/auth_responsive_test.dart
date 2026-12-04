import 'package:bloc_test/bloc_test.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_bloc/flutter_bloc.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tawseel/core/di/injection.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/features/auth/presentation/cubit/auth_cubit.dart';
import 'package:tawseel/features/auth/presentation/cubit/auth_state.dart';
import 'package:tawseel/features/auth/presentation/views/login_screen.dart';
import 'package:tawseel/features/auth/presentation/views/otp_verify_screen.dart';
import 'package:tawseel/features/auth/presentation/views/register_screen.dart';

class _AuthCubit extends MockCubit<AuthState> implements AuthCubit {}

void main() {
  setUpAll(() async {
    final font = FontLoader('Cairo')
      ..addFont(rootBundle.load('assets/fonts/Cairo-Variable.ttf'));
    await font.load();
  });

  for (final size in [
    const Size(320, 568),
    const Size(568, 320),
    const Size(1024, 768),
  ]) {
    for (final screen in ['phone', 'otp', 'register']) {
      testWidgets(
        '$screen remains reachable with keyboard and 2x text at $size',
        (tester) async {
          final cubit = _AuthCubit();
          whenListen(
            cubit,
            const Stream<AuthState>.empty(),
            initialState: screen == 'otp'
                ? OtpVerifyError(
                    List.filled(12, 'تعذر التحقق، حاول مرة أخرى').join(' '),
                  )
                : const AuthInitial(),
          );
          when(() => cubit.isBusy).thenReturn(false);
          when(() => cubit.needsProfile).thenReturn(false);
          when(() => cubit.phoneNumber).thenReturn(null);
          when(() => cubit.needsOtpResend).thenReturn(false);
          when(() => cubit.otpRetryAt).thenReturn(null);
          when(() => cubit.hasActiveCooldown).thenReturn(false);
          getIt.registerFactory<AuthCubit>(() => cubit);
          addTearDown(() => getIt.unregister<AuthCubit>());

          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = size;
          tester.view.viewInsets = FakeViewPadding(
            bottom: size.height > size.width ? 250 : 100,
          );
          tester.view.viewPadding = const FakeViewPadding(top: 24, bottom: 20);
          tester.view.padding = const FakeViewPadding(top: 24);
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);
          addTearDown(tester.view.resetViewInsets);
          addTearDown(tester.view.resetViewPadding);
          addTearDown(tester.view.resetPadding);

          await tester.pumpWidget(
            MaterialApp(
              theme: AppTheme.lightTheme,
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(
                  context,
                ).copyWith(textScaler: TextScaler.linear(2)),
                child: child!,
              ),
              home: BlocProvider<AuthCubit>.value(
                value: cubit,
                child: switch (screen) {
                  'phone' => const LoginScreen(),
                  'otp' => const OtpVerifyScreen(phoneNumber: '01000000000'),
                  _ => const RegisterScreen(),
                },
              ),
            ),
          );
          expect(tester.takeException(), isNull);
          final fields = find.byType(TextField);
          await tester.ensureVisible(fields.last);
          await tester.pumpAndSettle();
          expect(fields.last.hitTestable(), findsOneWidget);
          await tester.tap(fields.last);
          await tester.pumpAndSettle();
          final editable = tester.state<EditableTextState>(
            find.byType(EditableText).last,
          );
          expect(editable.widget.focusNode.hasFocus, isTrue);
          await tester.enterText(
            fields.last,
            screen == 'register' ? 'عنوان طويل للتجربة' : '1',
          );
          // Focus and text changes schedule caret reveal after layout.
          await tester.pumpAndSettle();
          expect(
            fields.last.hitTestable(),
            findsOneWidget,
            reason:
                'Field ${tester.getRect(fields.last)}, '
                'viewport ${tester.getRect(find.byType(SingleChildScrollView).first)}',
          );
          final viewport = tester.getRect(
            find.byType(SingleChildScrollView).first,
          );
          expect(
            viewport.bottom,
            lessThanOrEqualTo(size.height - tester.view.viewInsets.bottom),
          );
          final caret = editable.renderEditable
              .getLocalRectForCaret(
                TextPosition(offset: editable.widget.controller.text.length),
              )
              .shift(editable.renderEditable.localToGlobal(Offset.zero));
          expect(caret.top, greaterThanOrEqualTo(viewport.top));
          expect(caret.bottom, lessThanOrEqualTo(viewport.bottom));
          expect(caret.left, greaterThanOrEqualTo(viewport.left));
          expect(caret.right, lessThanOrEqualTo(viewport.right));
          if (screen != 'register') {
            expect(editable.renderEditable.textDirection, TextDirection.ltr);
          }
          final action = find.text(
            screen == 'otp' ? 'إعادة الإرسال' : 'متابعة',
          );
          await tester.ensureVisible(action);
          await tester.pump();
          expect(action.hitTestable(), findsOneWidget);
          if (screen == 'register') {
            final checkbox = find.byType(Checkbox);
            await tester.ensureVisible(checkbox);
            await tester.pump();
            expect(tester.getSize(checkbox).width, greaterThanOrEqualTo(48));
            expect(tester.getSize(checkbox).height, greaterThanOrEqualTo(48));
            await tester.tap(checkbox);
            await tester.pump();
            expect(tester.widget<Checkbox>(checkbox).value, isTrue);
            await tester.ensureVisible(find.text('سياسة الخصوصية'));
            await tester.pump();
            expect(find.text('سياسة الخصوصية').hitTestable(), findsOneWidget);
          }
          expect(tester.takeException(), isNull);
          await tester.pumpWidget(const SizedBox.shrink());
        },
      );
    }
  }
}
