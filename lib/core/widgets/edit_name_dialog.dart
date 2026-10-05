import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../utils/app_regex.dart';
import 'app_input_decoration.dart';

/// Edits a profile name or address and returns the trimmed value, or null
/// if cancelled. Invalid values remain open for correction.
///
/// The controller is owned by a dedicated `State`, not created inline and
/// disposed manually after `showDialog` returns — a manual dispose (even
/// deferred a frame) races the dialog's own closing animation, which still
/// rebuilds the TextField for several more frames after `Navigator.pop`
/// returns. That race is what threw "TextEditingController was used after
/// being disposed" / "'_dependents.isEmpty': is not true". Letting the
/// framework call `dispose()` on this widget's own State — which it only
/// does once the route is truly removed — avoids the race entirely.
Future<String?> showEditNameDialog(
  BuildContext context,
  String currentName, {
  bool isAddress = false,
}) {
  return showDialog<String>(
    context: context,
    builder: (ctx) => Directionality(
      textDirection: TextDirection.rtl,
      child: _EditNameDialog(currentName: currentName, isAddress: isAddress),
    ),
  );
}

class _EditNameDialog extends StatefulWidget {
  final String currentName;
  final bool isAddress;
  const _EditNameDialog({required this.currentName, required this.isAddress});

  @override
  State<_EditNameDialog> createState() => _EditNameDialogState();
}

class _EditNameDialogState extends State<_EditNameDialog> {
  late final TextEditingController _controller = TextEditingController(
    text: widget.currentName,
  );
  bool _submitting = false;
  String? _errorText;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _cancel(BuildContext context) {
    FocusScope.of(context).unfocus();
    Navigator.pop(context, null);
  }

  void _submit(BuildContext context) {
    if (_submitting) return;
    final value = _controller.text.trim();
    if (value.isEmpty || value.length > 50) {
      setState(() {
        _errorText = widget.isAddress
            ? 'أدخل العنوان (حتى 50 حرفاً)'
            : 'أدخل الاسم (حتى 50 حرفاً)';
      });
      return;
    }
    setState(() => _submitting = true);
    // Drop focus before popping — while an IME composing session is open
    // (Arabic input goes through one), tearing down this TextField
    // mid-composition is what triggered the crash.
    FocusScope.of(context).unfocus();
    Navigator.pop(context, value);
  }

  @override
  Widget build(BuildContext context) {
    final actions = <Widget>[
      TextButton(
        onPressed: _submitting ? null : () => _cancel(context),
        child: const Text('إلغاء', style: TextStyle(fontFamily: 'Cairo')),
      ),
      ElevatedButton(
        style: ElevatedButton.styleFrom(minimumSize: const Size(64, 48)),
        onPressed: _submitting ? null : () => _submit(context),
        child: const Text('حفظ', style: TextStyle(fontFamily: 'Cairo')),
      ),
    ];
    return LayoutBuilder(
      builder: (context, constraints) {
        // Below 120px the fixed action row and dialog padding crowd out the field.
        final scrollActions =
            constraints.maxHeight - MediaQuery.viewInsetsOf(context).bottom <
            120;
        return AlertDialog(
          scrollable: true,
          insetPadding: const EdgeInsets.symmetric(
            horizontal: 16,
            vertical: 12,
          ),
          constraints: const BoxConstraints(maxWidth: 480),
          titlePadding: const EdgeInsets.fromLTRB(20, 20, 20, 0),
          contentPadding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
          actionsPadding: const EdgeInsets.fromLTRB(20, 8, 20, 16),
          title: Text(
            widget.isAddress ? 'تعديل العنوان' : 'تعديل الاسم الكامل',
            style: const TextStyle(fontFamily: 'Cairo'),
          ),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SizedBox(
                // Fill the available dialog width instead of sizing to its text.
                width: double.maxFinite,
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  textInputAction: TextInputAction.done,
                  // Validate address length on save so legacy values are never truncated
                  // by the first keystroke, paste, or IME composition update.
                  inputFormatters: widget.isAddress
                      ? [AppRegex.denyEmoji]
                      : AppRegex.freeTextFormatters(maxLength: 50),
                  minLines: 1,
                  maxLines: widget.isAddress ? 4 : 1,
                  maxLength: widget.isAddress ? 50 : null,
                  maxLengthEnforcement: MaxLengthEnforcement.none,
                  onSubmitted: (_) => _submit(context),
                  style: const TextStyle(fontFamily: 'Cairo', fontSize: 15),
                  decoration: appInputDecoration(
                    widget.isAddress ? 'العنوان' : 'الاسم الكامل',
                  ).copyWith(errorText: _errorText, errorMaxLines: 3),
                ),
              ),
              if (scrollActions)
                Padding(
                  padding: const EdgeInsets.only(top: 16),
                  child: OverflowBar(
                    alignment: MainAxisAlignment.end,
                    overflowAlignment: OverflowBarAlignment.end,
                    children: actions,
                  ),
                ),
            ],
          ),
          actions: scrollActions ? null : actions,
        );
      },
    );
  }
}
