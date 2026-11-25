import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/utils/app_regex.dart';

void main() {
  group('EgyptianPhoneInputFormatter', () {
    const formatter = EgyptianPhoneInputFormatter();

    TextEditingValue format(String newText, {String oldText = ''}) {
      return formatter.formatEditUpdate(
        TextEditingValue(
          text: oldText,
          selection: TextSelection.collapsed(offset: oldText.length),
        ),
        TextEditingValue(
          text: newText,
          selection: TextSelection.collapsed(offset: newText.length),
        ),
      );
    }

    test('normalizes pasted number with +20 prefix', () {
      final result = format('+201012345678');
      expect(result.text, '01012345678');
      expect(result.selection.baseOffset, 11);
      expect(AppRegex.phone.hasMatch(result.text), isTrue);
    });

    test('normalizes pasted number with 0020 prefix', () {
      final result = format('00201112345678');
      expect(result.text, '01112345678');
      expect(result.selection.baseOffset, 11);
      expect(AppRegex.phone.hasMatch(result.text), isTrue);
    });

    test('normalizes pasted number with 20 prefix and no plus', () {
      final result = format('201212345678');
      expect(result.text, '01212345678');
      expect(result.selection.baseOffset, 11);
      expect(AppRegex.phone.hasMatch(result.text), isTrue);
    });

    test('normalizes pasted number with spaces and dashes (+20 15-1234-5678)', () {
      final result = format('+20 15-1234-5678');
      expect(result.text, '01512345678');
      expect(result.selection.baseOffset, 11);
      expect(AppRegex.phone.hasMatch(result.text), isTrue);
    });

    test('normalizes Arabic-Indic numerals (+٢٠١٠١٢٣٤٥٦٧٨)', () {
      final result = format('+٢٠١٠١٢٣٤٥٦٧٨');
      expect(result.text, '01012345678');
      expect(result.selection.baseOffset, 11);
      expect(AppRegex.phone.hasMatch(result.text), isTrue);
    });

    test('normalizes 10-digit number without leading 0 (copied from WhatsApp)', () {
      final result = format('1012345678');
      expect(result.text, '01012345678');
      expect(result.selection.baseOffset, 11);
      expect(AppRegex.phone.hasMatch(result.text), isTrue);
    });

    test('preserves normal digit-by-digit typing', () {
      var current = format('0');
      expect(current.text, '0');

      current = format('01', oldText: '0');
      expect(current.text, '01');

      current = format('010', oldText: '01');
      expect(current.text, '010');

      current = format('01012345678', oldText: '0101234567');
      expect(current.text, '01012345678');
    });

    test('caps at 11 digits', () {
      final result = format('01012345678999');
      expect(result.text, '01012345678');
      expect(result.text.length, 11);
    });

    test('preserves empty text', () {
      final result = format('');
      expect(result.text, '');
    });
  });
}
