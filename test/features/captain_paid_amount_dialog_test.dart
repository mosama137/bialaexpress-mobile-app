import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/widgets/app_dialog.dart';

void main() {
  testWidgets('amount dialog rejects zero and normalizes valid amounts', (
    tester,
  ) async {
    String? result;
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

    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('amount-dialog-field')), '0');
    await tester.tap(find.text('تأكيد'));
    await tester.pump();
    expect(find.text('أدخل مبلغاً صحيحاً أكبر من صفر'), findsOneWidget);

    await tester.enterText(
      find.byKey(const Key('amount-dialog-field')),
      '125.5',
    );
    await tester.tap(find.text('تأكيد'));
    await tester.pumpAndSettle();
    expect(result, '125.50');
  });
}
