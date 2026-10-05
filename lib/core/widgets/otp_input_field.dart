import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';

class OtpInputField extends StatefulWidget {
  final int length;
  final ValueChanged<String> onCompleted;
  final bool enabled;

  const OtpInputField({
    super.key,
    required this.length,
    required this.onCompleted,
    this.enabled = true,
  });

  @override
  State<OtpInputField> createState() => _OtpInputFieldState();
}

class _OtpInputFieldState extends State<OtpInputField> {
  late final List<TextEditingController> _controllers;
  late final List<FocusNode> _focusNodes;

  @override
  void initState() {
    super.initState();
    _controllers = List.generate(widget.length, (_) => TextEditingController());
    _focusNodes = List.generate(widget.length, (_) => FocusNode());
  }

  @override
  void dispose() {
    for (final c in _controllers) {
      c.dispose();
    }
    for (final f in _focusNodes) {
      f.dispose();
    }
    super.dispose();
  }

  void _fill(String raw, {int start = 0}) {
    final digits = raw.replaceAll(RegExp(r'\D'), '');

    if (digits.isEmpty) {
      _controllers[start].text = '';
      if (start > 0) _focusNodes[start - 1].requestFocus();
      return;
    }

    if (digits.length == 1) {
      _controllers[start].text = digits;
      if (start < widget.length - 1) {
        _focusNodes[start + 1].requestFocus();
      } else {
        _focusNodes[start].unfocus();
      }
    } else {
      // Handles pasting or system auto-fill of multi-digit strings
      final from = digits.length >= widget.length ? 0 : start;
      for (var i = 0; i < widget.length; i++) {
        final di = i - from;
        if (di >= 0 && di < digits.length) {
          _controllers[i].text = digits[di];
        } else if (di >= 0) {
          _controllers[i].text = '';
        }
      }

      final filled = from + digits.length;
      if (filled >= widget.length) {
        _focusNodes[widget.length - 1].unfocus();
      } else {
        _focusNodes[filled].requestFocus();
      }
    }

    final combined = _controllers.map((c) => c.text).join();
    if (combined.length == widget.length) {
      widget.onCompleted(combined);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AutofillGroup(
      child: Directionality(
        textDirection: TextDirection.ltr,
        child: LayoutBuilder(
          builder: (context, constraints) {
            final digitSize = MediaQuery.textScalerOf(context).scale(20);
            final minWidth = math.max(48.0, digitSize + 24);
            final availableWidth = constraints.hasBoundedWidth
                ? constraints.maxWidth
                : widget.length * (minWidth + 8) - 8;
            final fittingColumns = math.max(
              1,
              ((availableWidth + 8) / (minWidth + 8)).floor(),
            );
            final rows = (widget.length / fittingColumns).ceil();
            final columns = (widget.length / rows).ceil();
            final width = math.min(
              math.max(56.0, minWidth),
              (availableWidth - (columns - 1) * 8) / columns,
            );
            // Keep readable touch targets; use balanced rows rather than squeeze digits.
            return Center(
              child: SizedBox(
                width: columns * width + (columns - 1) * 8,
                child: Wrap(
                  alignment: WrapAlignment.center,
                  spacing: 8,
                  runSpacing: 12,
                  children: List.generate(widget.length, (i) {
                    return SizedBox(
                      width: width,
                      child: TextField(
                        controller: _controllers[i],
                        focusNode: _focusNodes[i],
                        enabled: widget.enabled,
                        textAlign: TextAlign.center,
                        keyboardType: TextInputType.number,
                        textInputAction: i == widget.length - 1
                            ? TextInputAction.done
                            : TextInputAction.next,
                        // Attaches system OTP auto-fill to the first digit field
                        autofillHints: i == 0
                            ? const [AutofillHints.oneTimeCode]
                            : null,
                        style: const TextStyle(
                          fontFamily: 'Cairo',
                          fontSize: 20,
                          fontWeight: FontWeight.bold,
                        ),
                        inputFormatters: [
                          FilteringTextInputFormatter.digitsOnly,
                          LengthLimitingTextInputFormatter(widget.length),
                        ],
                        decoration: InputDecoration(
                          counterText: '',
                          contentPadding: const EdgeInsets.symmetric(
                            vertical: 12,
                          ),
                          filled: true,
                          fillColor: AppColors.white,
                          border: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.olive,
                            ),
                          ),
                          enabledBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.olive,
                            ),
                          ),
                          focusedBorder: OutlineInputBorder(
                            borderRadius: BorderRadius.circular(12),
                            borderSide: const BorderSide(
                              color: AppColors.primaryDark,
                              width: 1.5,
                            ),
                          ),
                        ),
                        onChanged: (v) => _fill(v, start: i),
                      ),
                    );
                  }),
                ),
              ),
            );
          },
        ),
      ),
    );
  }
}
