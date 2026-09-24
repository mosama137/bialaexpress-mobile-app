import 'dart:async';

import 'package:clock/clock.dart';
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

class ResendCountdownTimer extends StatefulWidget {
  final DateTime? retryAt;
  final VoidCallback onResend;
  final bool enabled;

  const ResendCountdownTimer({super.key, required this.retryAt, required this.onResend, this.enabled = true});

  @override
  State<ResendCountdownTimer> createState() => _ResendCountdownTimerState();
}

class _ResendCountdownTimerState extends State<ResendCountdownTimer> with WidgetsBindingObserver {
  Duration _remaining = Duration.zero;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _startTimer();
  }

  @override
  void didUpdateWidget(covariant ResendCountdownTimer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.retryAt != widget.retryAt) _startTimer();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      setState(_startTimer);
    }
  }

  void _updateRemaining() {
    final milliseconds = widget.retryAt?.difference(clock.now()).inMilliseconds ?? 0;
    _remaining = milliseconds > 0
        ? Duration(seconds: (milliseconds / 1000).ceil())
        : Duration.zero;
  }

  void _startTimer() {
    _timer?.cancel();
    _updateRemaining();
    if (_remaining == Duration.zero) return;
    _timer = Timer.periodic(const Duration(seconds: 1), (timer) {
      setState(_updateRemaining);
      if (_remaining == Duration.zero) timer.cancel();
    });
  }

  void _handleResend() {
    _updateRemaining();
    if (!widget.enabled || _remaining > Duration.zero) return;
    widget.onResend();
  }

  @override
  void dispose() {
    _timer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  String _format(Duration d) {
    final m = d.inMinutes.remainder(60).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  @override
  Widget build(BuildContext context) {
    if (_remaining == Duration.zero) {
      return TextButton(
        onPressed: widget.enabled ? _handleResend : null,
        child: const Text(
          'إعادة الإرسال',
          style: TextStyle(
            fontFamily: 'Cairo',
            fontSize: 14,
            fontWeight: FontWeight.w600,
            color: AppColors.primaryDark,
          ),
        ),
      );
    }
    return Text(
      _format(_remaining),
      style: const TextStyle(fontFamily: 'Cairo', fontSize: 14, color: AppColors.textSecondary),
    );
  }
}
