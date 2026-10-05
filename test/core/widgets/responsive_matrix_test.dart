import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/core/widgets/app_content.dart';
import 'package:tawseel/core/widgets/app_dialog.dart';
import 'package:tawseel/core/widgets/checkout_layout.dart';
import 'package:tawseel/core/widgets/edit_name_dialog.dart';

const _sizes = [
  Size(320, 568),
  Size(360, 640),
  Size(360, 800),
  Size(393, 873),
  Size(412, 915),
  Size(430, 932),
  Size(480, 1040),
  Size(600, 960),
  Size(800, 1280),
  Size(1024, 1366),
  Size(1366, 1024),
  Size(568, 320),
];
const _insets = EdgeInsets.fromLTRB(28, 54, 16, 34);

Future<void> _pump(
  WidgetTester tester,
  Size size,
  Widget home, {
  double scale = 1,
}) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = size;
  addTearDown(tester.view.resetDevicePixelRatio);
  addTearDown(tester.view.resetPhysicalSize);
  addTearDown(tester.view.resetViewInsets);
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) {
        final data = MediaQuery.of(context);
        return MediaQuery(
          data: data.copyWith(
            viewPadding: _insets,
            padding: _insets.copyWith(
              bottom: math.max(0, _insets.bottom - data.viewInsets.bottom),
            ),
            textScaler: TextScaler.linear(scale),
          ),
          child: Directionality(
            textDirection: TextDirection.rtl,
            child: child!,
          ),
        );
      },
      home: home,
    ),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> _reach(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(tester.element(target), alignment: 0.5);
  await tester.pumpAndSettle();
  expect(target.hitTestable(), findsOneWidget);
  final bounds = tester.getRect(target);
  final view = tester.view;
  expect(bounds.left, greaterThanOrEqualTo(_insets.left));
  expect(
    bounds.right,
    lessThanOrEqualTo(view.physicalSize.width - _insets.right),
  );
  expect(bounds.center.dy, greaterThanOrEqualTo(_insets.top));
  expect(
    bounds.center.dy,
    lessThan(view.physicalSize.height - math.max(34, view.viewInsets.bottom)),
  );
  expect(tester.takeException(), isNull);
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'Cairo',
    )..addFont(rootBundle.load('assets/fonts/Cairo-Variable.ttf'))).load();
  });

  for (final size in _sizes) {
    testWidgets(
      'AppContent consumes safe insets once and caps width at $size',
      (tester) async {
        const contentKey = ValueKey('content');
        late EdgeInsets remainingInsets;
        await _pump(
          tester,
          size,
          Scaffold(
            body: AppContent(
              top: true,
              child: SafeArea(
                child: Builder(
                  builder: (context) {
                    remainingInsets = MediaQuery.paddingOf(context);
                    expect(Directionality.of(context), TextDirection.rtl);
                    return const SizedBox.expand(key: contentKey);
                  },
                ),
              ),
            ),
          ),
        );
        final available = size.width - _insets.horizontal;
        final width = math.min(840.0, available);
        expect(
          tester.getRect(find.byKey(contentKey)),
          Rect.fromLTWH(
            _insets.left + (available - width) / 2,
            54,
            width,
            size.height - 54 - 34,
          ),
        );
        expect(remainingInsets, EdgeInsets.zero);
      },
    );

    for (final scale in [1.0, 2.0]) {
      testWidgets(
        'Checkout footer and draft survive keyboard at $size/$scale',
        (tester) async {
          var taps = 0;
          await _pump(
            tester,
            size,
            Scaffold(
              body: AppContent(
                top: true,
                child: CheckoutLayout(
                  content: Column(
                    children: [TextFormField(), const SizedBox(height: 1400)],
                  ),
                  footer: Padding(
                    padding: const EdgeInsets.all(16),
                    child: ElevatedButton(
                      onPressed: () => taps++,
                      child: const Text('تأكيد الطلب'),
                    ),
                  ),
                ),
              ),
            ),
            scale: scale,
          );
          final field = find.byType(TextFormField);
          await tester.enterText(field, 'عنوان تجريبي');
          final state = tester.state<FormFieldState<String>>(field);
          final focus = tester
              .widget<EditableText>(find.byType(EditableText))
              .focusNode;
          for (final keyboard in [
            0.0,
            size.height == 320 ? 180.0 : 300.0,
            0.0,
          ]) {
            tester.view.viewInsets = FakeViewPadding(bottom: keyboard);
            await tester.pumpAndSettle();
            expect(tester.state(field), same(state));
            expect(state.value, 'عنوان تجريبي');
            expect(focus.hasFocus, isTrue);
            final action = find.byType(ElevatedButton);
            await _reach(tester, action);
            await tester.tap(action);
          }
          expect(taps, 3);
        },
      );

      testWidgets('long confirmation actions return results at $size/$scale', (
        tester,
      ) async {
        late BuildContext context;
        await _pump(
          tester,
          size,
          Scaffold(
            body: Builder(
              builder: (ctx) {
                context = ctx;
                return const SizedBox.expand();
              },
            ),
          ),
          scale: scale,
        );
        tester.view.viewInsets = FakeViewPadding(
          bottom: size.height == 320 ? 180 : 300,
        );
        await tester.pumpAndSettle();
        for (final confirm in [false, true]) {
          final result = AppDialog.confirm(
            context,
            title: 'تأكيد بيانات الطلب قبل المتابعة',
            message:
                'يرجى مراجعة العنوان وبيانات المستلم قبل إرسال الطلب. ' * 20,
            primaryLabel: 'تأكيد إرسال الطلب',
            secondaryLabel: 'العودة لتعديل البيانات',
          );
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
          for (final action in [
            find.byType(OutlinedButton),
            find.byType(ElevatedButton),
          ]) {
            await _reach(tester, action);
          }
          final action = confirm
              ? find.byType(ElevatedButton)
              : find.byType(OutlinedButton);
          await _reach(tester, action);
          await tester.tap(action);
          await tester.pumpAndSettle();
          expect(await result, confirm);
          expect(find.byType(AlertDialog), findsNothing);
          expect(tester.takeException(), isNull);
        }
      });
    }
  }

  for (final scale in [1.0, 2.0]) {
    for (final isAddress in [false, true]) {
      testWidgets(
        'edit ${isAddress ? "address" : "name"} in 568x320/IME/$scale',
        (tester) async {
          late BuildContext context;
          await _pump(
            tester,
            const Size(568, 320),
            Scaffold(
              body: Builder(
                builder: (ctx) {
                  context = ctx;
                  return const SizedBox.expand();
                },
              ),
            ),
            scale: scale,
          );
          tester.view.viewInsets = const FakeViewPadding(bottom: 180);
          await tester.pumpAndSettle();
          for (final save in [false, true]) {
            final result = showEditNameDialog(
              context,
              'قيمة حالية',
              isAddress: isAddress,
            );
            await tester.pumpAndSettle();
            expect(tester.takeException(), isNull);
            final field = find.byType(TextField);
            await _reach(tester, field);
            await tester.enterText(field, '   ');
            await tester.pumpAndSettle();
            await _reach(tester, find.byType(ElevatedButton));
            await tester.tap(find.byType(ElevatedButton));
            await tester.pumpAndSettle();
            expect(
              tester.widget<TextField>(field).decoration!.errorText,
              isNotNull,
            );
            expect(tester.takeException(), isNull);
            await _reach(tester, field);
            await tester.enterText(field, ' نص جديد ');
            await tester.pumpAndSettle();
            final focus = tester
                .widget<EditableText>(find.byType(EditableText))
                .focusNode;
            expect(focus.hasFocus, isTrue);
            final action = save
                ? find.byType(ElevatedButton)
                : find.byType(TextButton);
            await _reach(tester, action);
            await tester.tap(action);
            await tester.pump();
            expect(focus.hasFocus, isFalse);
            await tester.pumpAndSettle();
            expect(await result, save ? 'نص جديد' : isNull);
            expect(find.byType(AlertDialog), findsNothing);
            expect(tester.takeException(), isNull);
          }
        },
      );
    }
  }
}
