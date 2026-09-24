// Tawseel-Management-System/test/core/widgets/otp_input_field_test.dart
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/widgets/otp_input_field.dart';

void main() {
  testWidgets('OtpInputField calls onCompleted once all boxes filled', (
    tester,
  ) async {
    String? completedValue;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: OtpInputField(
            length: 6,
            onCompleted: (v) => completedValue = v,
          ),
        ),
      ),
    );

    final fields = find.byType(TextField);
    expect(fields, findsNWidgets(6));

    for (var i = 0; i < 6; i++) {
      await tester.enterText(fields.at(i), '${i + 1}');
      await tester.pump();
    }

    expect(completedValue, '123456');
  });

  testWidgets('six OTP cells use balanced rows on narrow screens', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Center(
            child: SizedBox(
              width: 288,
              child: OtpInputField(length: 6, onCompleted: (_) {}),
            ),
          ),
        ),
      ),
    );
    final fields = find.byType(TextField);
    expect(
      tester.getTopLeft(fields.at(0)).dy,
      tester.getTopLeft(fields.at(2)).dy,
    );
    expect(
      tester.getTopLeft(fields.at(3)).dy,
      greaterThan(tester.getTopLeft(fields.at(2)).dy),
    );
    expect(
      tester.getTopLeft(fields.at(3)).dy,
      tester.getTopLeft(fields.at(5)).dy,
    );
    expect(tester.takeException(), isNull);
  });
}
