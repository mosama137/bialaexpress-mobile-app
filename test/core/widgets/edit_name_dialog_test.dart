import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/theme/app_theme.dart';
import 'package:tawseel/core/widgets/app_input_decoration.dart';
import 'package:tawseel/core/widgets/edit_name_dialog.dart';

Future<void> openDialog(
  WidgetTester tester, {
  String currentValue = 'العنوان الحالي',
  bool isAddress = true,
  double textScale = 1,
  double keyboardHeight = 0,
  ValueChanged<String?>? onResult,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      theme: AppTheme.lightTheme,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      builder: (context, child) => MediaQuery(
        data: MediaQuery.of(context).copyWith(
          textScaler: TextScaler.linear(textScale),
          padding: const EdgeInsets.fromLTRB(12, 24, 12, 20),
          viewInsets: EdgeInsets.only(bottom: keyboardHeight),
        ),
        child: Directionality(textDirection: TextDirection.rtl, child: child!),
      ),
      home: Scaffold(
        body: Builder(
          builder: (context) => TextButton(
            onPressed: () async {
              final result = await showEditNameDialog(
                context,
                currentValue,
                isAddress: isAddress,
              );
              onResult?.call(result);
            },
            child: const Text('تعديل'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('تعديل'));
  await tester.pumpAndSettle();
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  setUpAll(() async {
    await (FontLoader(
      'Cairo',
    )..addFont(rootBundle.load('assets/fonts/Cairo-Variable.ttf'))).load();
  });
  testWidgets('address uses rounded shared decoration and Cairo 15', (
    tester,
  ) async {
    await openDialog(tester);
    final field = tester.widget<TextField>(find.byType(TextField));
    final expected = appInputDecoration('العنوان');
    expect(field.decoration!.filled, expected.filled);
    expect(field.decoration!.fillColor, expected.fillColor);
    expect(field.decoration!.enabledBorder, expected.enabledBorder);
    expect(field.decoration!.focusedBorder, expected.focusedBorder);
    expect(field.decoration!.contentPadding, expected.contentPadding);
    expect(field.decoration!.hintStyle, expected.hintStyle);
    expect(field.style!.fontFamily, 'Cairo');
    expect(field.style!.fontSize, 15);
  });

  testWidgets('saves a trimmed 50-character address', (tester) async {
    String? result;
    final address = 'ع' * 50;
    await openDialog(tester, onResult: (value) => result = value);
    await tester.enterText(find.byType(TextField), ' $address ');
    await tester.tap(find.text('حفظ'));
    await tester.pumpAndSettle();
    expect(result, address);
    expect(find.byType(AlertDialog), findsNothing);
    expect(tester.takeException(), isNull);
  });

  for (final invalid in ['ع' * 51, '   ']) {
    testWidgets(
      'rejects address of length ${invalid.length} without truncating',
      (tester) async {
        var returned = false;
        await openDialog(tester, onResult: (_) => returned = true);
        await tester.enterText(find.byType(TextField), invalid);
        await tester.tap(find.text('حفظ'));
        await tester.pumpAndSettle();
        expect(find.text('أدخل العنوان (حتى 50 حرفاً)'), findsOneWidget);
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(returned, isFalse);
        expect(
          tester.widget<TextField>(find.byType(TextField)).controller!.text,
          invalid,
        );
      },
    );
  }

  testWidgets('opening and cancelling keeps the complete legacy address', (
    tester,
  ) async {
    final legacy = 'ع' * 80;
    String? result = 'not returned';
    await openDialog(
      tester,
      currentValue: legacy,
      onResult: (value) => result = value,
    );
    expect(
      tester.widget<TextField>(find.byType(TextField)).controller!.text,
      legacy,
    );
    await tester.tap(find.text('إلغاء'));
    await tester.pumpAndSettle();
    expect(result, isNull);
    expect(tester.takeException(), isNull);
  });

  testWidgets(
    'editing legacy address does not truncate and requires correction',
    (tester) async {
      final legacy = 'ع' * 80;
      String? result;
      await openDialog(
        tester,
        currentValue: legacy,
        onResult: (value) => result = value,
      );
      final edited = legacy.substring(1);
      await tester.enterText(find.byType(TextField), edited);
      expect(
        tester.widget<TextField>(find.byType(TextField)).controller!.text,
        edited,
      );
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(find.text('أدخل العنوان (حتى 50 حرفاً)'), findsOneWidget);
      expect(result, isNull);
      final corrected = legacy.substring(0, 50);
      await tester.enterText(find.byType(TextField), corrected);
      await tester.tap(find.text('حفظ'));
      await tester.pumpAndSettle();
      expect(result, corrected);
      expect(tester.takeException(), isNull);
    },
  );

  for (final isAddress in [true, false]) {
    for (final save in [true, false]) {
      testWidgets(
        '${isAddress ? 'address' : 'name'} ${save ? 'save' : 'cancel'} unfocuses active IME and survives closing animation',
        (tester) async {
          String? result;
          await openDialog(
            tester,
            isAddress: isAddress,
            onResult: (value) => result = value,
          );
          tester.testTextInput.updateEditingValue(
            const TextEditingValue(
              text: 'نص جديد',
              selection: TextSelection.collapsed(offset: 7),
              composing: TextRange(start: 0, end: 7),
            ),
          );
          await tester.pump();
          final editable = tester.widget<EditableText>(
            find.byType(EditableText),
          );
          expect(editable.focusNode.hasFocus, isTrue);
          await tester.tap(find.text(save ? 'حفظ' : 'إلغاء'));
          await tester.pump();
          expect(editable.focusNode.hasFocus, isFalse);
          await tester.pump(const Duration(milliseconds: 100));
          expect(tester.takeException(), isNull);
          await tester.pumpAndSettle();
          expect(result, save ? 'نص جديد' : isNull);
          expect(find.byType(AlertDialog), findsNothing);
          expect(tester.takeException(), isNull);
          await tester.tap(find.text('تعديل'));
          await tester.pumpAndSettle();
          await tester.tap(find.text('إلغاء'));
          await tester.pumpAndSettle();
          expect(tester.takeException(), isNull);
        },
      );
    }

    for (final scenario in [
      (size: const Size(320, 568), keyboard: 300.0, scale: 2.0),
      (size: const Size(640, 360), keyboard: 180.0, scale: 2.5),
      (size: const Size(320, 568), keyboard: 300.0, scale: 3.0),
      (size: const Size(1024, 768), keyboard: 0.0, scale: 2.0),
    ]) {
      testWidgets(
        '${isAddress ? 'address' : 'name'} dialog stays usable at ${scenario.size}, keyboard ${scenario.keyboard}, scale ${scenario.scale}',
        (tester) async {
          tester.view.devicePixelRatio = 1;
          tester.view.physicalSize = scenario.size;
          addTearDown(tester.view.resetDevicePixelRatio);
          addTearDown(tester.view.resetPhysicalSize);
          String? result;
          await openDialog(
            tester,
            isAddress: isAddress,
            currentValue: 'ع' * 50,
            textScale: scenario.scale,
            keyboardHeight: scenario.keyboard,
            onResult: (value) => result = value,
          );
          expect(tester.takeException(), isNull);
          if (isAddress) {
            await tester.enterText(find.byType(TextField), 'ع' * 51);
            await tester.tap(find.text('حفظ'));
            await tester.pumpAndSettle();
            expect(find.text('أدخل العنوان (حتى 50 حرفاً)'), findsOneWidget);
            expect(tester.takeException(), isNull);
          }
          expect(
            tester.widget<AlertDialog>(find.byType(AlertDialog)).scrollable,
            isTrue,
          );
          final dialogBounds = tester.getRect(
            find
                .descendant(
                  of: find.byType(Dialog),
                  matching: find.byType(Material),
                )
                .first,
          );
          expect(dialogBounds.width, lessThanOrEqualTo(560));
          for (final label in ['حفظ', 'إلغاء']) {
            final action = label == 'حفظ'
                ? find.widgetWithText(ElevatedButton, label)
                : find.widgetWithText(TextButton, label);
            expect(action.hitTestable(), findsOneWidget);
            final bounds = tester.getRect(action);
            expect(bounds.top, greaterThanOrEqualTo(0));
            expect(
              bounds.bottom,
              lessThanOrEqualTo(scenario.size.height - scenario.keyboard),
            );
            expect(bounds.left, greaterThanOrEqualTo(0));
            expect(bounds.right, lessThanOrEqualTo(scenario.size.width));
          }
          await tester.ensureVisible(find.byType(TextField));
          await tester.enterText(find.byType(TextField), 'عنوان جديد');
          await tester.tap(find.text('حفظ'));
          await tester.pumpAndSettle();
          expect(result, 'عنوان جديد');
          expect(find.byType(AlertDialog), findsNothing);
          expect(tester.takeException(), isNull);
        },
      );
    }
  }
}
