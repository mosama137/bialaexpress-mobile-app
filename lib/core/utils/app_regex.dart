import 'package:flutter/services.dart';

/// Shared input regexes/formatters used across every form in the app so
/// validation stays consistent and doesn't drift between screens.
class AppRegex {
  AppRegex._();

  static final phone = RegExp(r'^01[0-9]{9}$');
  static final lettersOnly = RegExp(r"^[a-zA-Z؀-ۿ\s'-]+$");
  static final hasLetter = RegExp(r'[a-zA-Z؀-ۿ]');

  /// Product names may carry digits and basic punctuation ("2 كيلو طماطم"),
  /// unlike person names — but never emoji or other symbols.
  static final productName = RegExp(r"^[a-zA-Z0-9؀-ۿ\s'/.,+-]+$");

  /// Quantity: up to 3 whole digits (1-999) with an optional 1-2 digit
  /// decimal part. Caps out at [maxQuantity] so a single item can't be
  /// entered with an unreasonable/typo'd quantity.
  static const int maxQuantity = 999;
  static final quantity = RegExp(r'^\d{1,3}(\.\d{1,2})?$');

  /// Blocks emojis and other symbols unrelated to names/addresses/notes.
  static final emoji = RegExp(
    r'[\u{1F300}-\u{1FAFF}\u{2600}-\u{27BF}\u{1F1E6}-\u{1F1FF}\u{2B00}-\u{2BFF}\u{2190}-\u{21FF}]',
    unicode: true,
  );

  static final denyEmoji = FilteringTextInputFormatter.deny(emoji);
  static final digitsOnly = FilteringTextInputFormatter.digitsOnly;

  static List<TextInputFormatter> nameFormatters({int maxLength = 50}) => [
    FilteringTextInputFormatter.deny(RegExp(r'[0-9]')),
    denyEmoji,
    LengthLimitingTextInputFormatter(maxLength),
  ];

  static List<TextInputFormatter> phoneFormatters() => [
    digitsOnly,
    LengthLimitingTextInputFormatter(11),
  ];

  static List<TextInputFormatter> freeTextFormatters({int maxLength = 300}) => [
    denyEmoji,
    LengthLimitingTextInputFormatter(maxLength),
  ];
}
