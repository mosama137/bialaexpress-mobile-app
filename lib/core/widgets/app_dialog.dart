import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import '../models/internal_shipment.dart';
import '../theme/app_colors.dart';

/// Unified, RTL-aware alert dialog with scrollable content and wrapping actions.
/// [primaryLabel] is the highlighted action, [secondaryLabel] the muted one.
class AppDialog {
  AppDialog._();

  static Future<bool?> confirm(
    BuildContext context, {
    required String title,
    required String message,
    required String primaryLabel,
    String? secondaryLabel,
    bool isDestructive = false,
  }) {
    return showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        // A keyboard can leave less height than the wrapping action buttons.
        final scrollActions = MediaQuery.viewInsetsOf(dialogContext).bottom > 0;
        final actions = <Widget>[
          if (secondaryLabel != null)
            OutlinedButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              style: OutlinedButton.styleFrom(
                foregroundColor: AppColors.textSecondary,
                side: const BorderSide(color: AppColors.border),
                minimumSize: const Size(64, 52),
                padding: const EdgeInsets.symmetric(
                  horizontal: 16,
                  vertical: 12,
                ),
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              child: Text(
                secondaryLabel,
                textAlign: TextAlign.center,
                style: const TextStyle(
                  fontFamily: 'Cairo',
                  fontWeight: FontWeight.bold,
                ),
              ),
            ),
          ElevatedButton(
            onPressed: () => Navigator.of(dialogContext).pop(true),
            style: ElevatedButton.styleFrom(
              backgroundColor: isDestructive
                  ? AppColors.error
                  : AppColors.primaryDark,
              foregroundColor: AppColors.white,
              elevation: 0,
              minimumSize: const Size(64, 52),
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(12),
              ),
            ),
            child: Text(
              primaryLabel,
              textAlign: TextAlign.center,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
              ),
            ),
          ),
        ];
        return Directionality(
          textDirection: TextDirection.rtl,
          child: AlertDialog(
            scrollable: true,
            insetPadding: scrollActions
                ? const EdgeInsets.symmetric(horizontal: 16, vertical: 12)
                : null,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(18),
            ),
            backgroundColor: AppColors.white,
            title: Text(
              title,
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
                color: AppColors.textPrimary,
              ),
            ),
            content: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  message,
                  style: const TextStyle(
                    fontFamily: 'Cairo',
                    color: AppColors.textSecondary,
                  ),
                ),
                if (scrollActions)
                  Padding(
                    padding: const EdgeInsets.only(top: 16),
                    child: OverflowBar(
                      alignment: MainAxisAlignment.end,
                      overflowAlignment: OverflowBarAlignment.end,
                      overflowSpacing: 10,
                      children: actions,
                    ),
                  ),
              ],
            ),
            actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            actionsOverflowButtonSpacing: 10,
            actions: scrollActions ? null : actions,
          ),
        );
      },
    );
  }

  static Future<String?> amount(
    BuildContext context, {
    required String title,
    required String message,
    required String fieldLabel,
    String? initialValue,
    String primaryLabel = 'تأكيد',
    String? secondaryLabel = 'تراجع',
  }) {
    return showDialog<String>(
      context: context,
      builder: (dialogContext) => _AmountDialog(
        title: title,
        message: message,
        fieldLabel: fieldLabel,
        initialValue: initialValue,
        primaryLabel: primaryLabel,
        secondaryLabel: secondaryLabel,
      ),
    );
  }
}

class _AmountDialog extends StatefulWidget {
  final String title;
  final String message;
  final String fieldLabel;
  final String? initialValue;
  final String primaryLabel;
  final String? secondaryLabel;

  const _AmountDialog({
    required this.title,
    required this.message,
    required this.fieldLabel,
    required this.initialValue,
    required this.primaryLabel,
    required this.secondaryLabel,
  });

  @override
  State<_AmountDialog> createState() => _AmountDialogState();
}

class _AmountDialogState extends State<_AmountDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.initialValue ?? '',
  );
  String? _error;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  String? _normalizedAmount() {
    final raw = _controller.text.trim();
    if (raw.isEmpty) return '0.00';
    if (!RegExp(r'^(0|[1-9][0-9]{0,7})(\.[0-9]{1,2})?$').hasMatch(raw)) {
      return null;
    }
    try {
      final cents = moneyCents(raw);
      return cents < 0 ? null : centsMoney(cents);
    } on FormatException {
      return null;
    }
  }

  void _submit() {
    final amount = _normalizedAmount();
    if (amount == null) {
      setState(() => _error = 'أدخل مبلغاً صحيحاً');
      return;
    }
    Navigator.of(context).pop(amount);
  }

  @override
  Widget build(BuildContext context) {
    final keyboardOpen = MediaQuery.viewInsetsOf(context).bottom > 0;
    final actions = <Widget>[
      if (widget.secondaryLabel != null)
        OutlinedButton(
          onPressed: () => Navigator.of(context).pop(),
          style: OutlinedButton.styleFrom(
            foregroundColor: AppColors.textSecondary,
            side: const BorderSide(color: AppColors.border),
            minimumSize: const Size(64, 52),
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(12),
            ),
          ),
          child: Text(
            widget.secondaryLabel!,
            textAlign: TextAlign.center,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontWeight: FontWeight.bold,
            ),
          ),
        ),
      ElevatedButton(
        onPressed: _submit,
        style: ElevatedButton.styleFrom(
          backgroundColor: AppColors.primaryDark,
          foregroundColor: AppColors.white,
          elevation: 0,
          minimumSize: const Size(64, 52),
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(12),
          ),
        ),
        child: Text(
          widget.primaryLabel,
          textAlign: TextAlign.center,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.bold,
          ),
        ),
      ),
    ];

    return Directionality(
      textDirection: TextDirection.rtl,
      child: AlertDialog(
        scrollable: true,
        insetPadding: keyboardOpen
            ? const EdgeInsets.symmetric(horizontal: 16, vertical: 12)
            : null,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
        backgroundColor: AppColors.white,
        title: Text(
          widget.title,
          style: const TextStyle(
            fontFamily: 'Cairo',
            fontWeight: FontWeight.bold,
            color: AppColors.textPrimary,
          ),
        ),
        content: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(
              widget.message,
              style: const TextStyle(
                fontFamily: 'Cairo',
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 16),
            TextField(
              key: const Key('amount-dialog-field'),
              controller: _controller,
              autofocus: true,
              keyboardType: const TextInputType.numberWithOptions(
                decimal: true,
              ),
              textAlign: TextAlign.center,
              textInputAction: TextInputAction.done,
              inputFormatters: [
                TextInputFormatter.withFunction(
                  (oldValue, newValue) =>
                      RegExp(
                        r'^[0-9]{0,8}(\.[0-9]{0,2})?$',
                      ).hasMatch(newValue.text)
                      ? newValue
                      : oldValue,
                ),
              ],
              onSubmitted: (_) => _submit(),
              onChanged: (_) {
                if (_error != null) setState(() => _error = null);
              },
              decoration: InputDecoration(
                labelText: widget.fieldLabel,
                hintText: '0.00',
                suffixText: 'ج.م',
                errorText: _error,
                border: OutlineInputBorder(
                  borderRadius: BorderRadius.circular(12),
                ),
              ),
              style: const TextStyle(
                fontFamily: 'Cairo',
                fontWeight: FontWeight.bold,
              ),
            ),
            if (keyboardOpen)
              Padding(
                padding: const EdgeInsets.only(top: 16),
                child: OverflowBar(
                  alignment: MainAxisAlignment.end,
                  overflowAlignment: OverflowBarAlignment.end,
                  overflowSpacing: 10,
                  children: actions,
                ),
              ),
          ],
        ),
        actionsPadding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
        actionsOverflowButtonSpacing: 10,
        actions: keyboardOpen ? null : actions,
      ),
    );
  }
}
