import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/widgets/app_dialog.dart';

void main() {
  testWidgets('amount dialog accepts zero/empty and normalizes valid amounts', (
    tester,
  ) async {
    String? result;

    Future<void> openDialog() async {
      result = null;
      await tester.tap(find.text('open'));
      await tester.pumpAndSettle();
    }

    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => ElevatedButton(
            onPressed: () async {
              result = await AppDialog.amount(
                context,
                title: 'تأكيد تجميع الطلب',
                message: 'أدخل المبلغ المدفوع',
                fieldLabel: 'المبلغ المدفوع في المتجر',
              );
            },
            child: const Text('open'),
          ),
        ),
      ),
    );

    await openDialog();
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();
    expect(result, '0.00');

    await openDialog();
    await tester.enterText(find.byKey(const Key('amount-dialog-field')), '0');
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();
    expect(result, '0.00');

    await openDialog();
    await tester.enterText(
      find.byKey(const Key('amount-dialog-field')),
      '125.5',
    );
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();
    expect(result, '125.50');

    await openDialog();
    await tester.enterText(
      find.byKey(const Key('amount-dialog-field')),
      '10000',
    );
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();
    expect(result, '10000.00');

    await openDialog();
    await tester.enterText(
      find.byKey(const Key('amount-dialog-field')),
      '10000.01',
    );
    await tester.tap(find.text('تأكيد'));
    await tester.pump();
    expect(find.text('الحد الأقصى للمبلغ المدفوع هو 10,000 ج.م'), findsOneWidget);
    expect(result, isNull);

    await tester.enterText(
      find.byKey(const Key('amount-dialog-field')),
      '99999999',
    );
    await tester.tap(find.text('تأكيد'));
    await tester.pump();
    expect(find.text('الحد الأقصى للمبلغ المدفوع هو 10,000 ج.م'), findsOneWidget);
    expect(result, isNull);

    await tester.enterText(
      find.byKey(const Key('amount-dialog-field')),
      '00',
    );
    await tester.tap(find.text('تأكيد'));
    await tester.pump();
    expect(find.text('أدخل مبلغاً صحيحاً'), findsOneWidget);
  });
}
