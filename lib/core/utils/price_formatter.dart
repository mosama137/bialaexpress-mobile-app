/// Shared formatting helpers for prices and quantities across shop & offers UI.
String formatPriceValue(String? rawPrice) {
  if (rawPrice == null || rawPrice.isEmpty) return '';
  final value = double.tryParse(rawPrice);
  if (value == null) return rawPrice;
  return value == value.roundToDouble()
      ? value.toInt().toString()
      : value.toStringAsFixed(2);
}

String formatQuantityValue(double qty) =>
    qty == qty.roundToDouble() ? qty.toInt().toString() : qty.toString();
