import 'package:flutter/material.dart';

/// Keeps controls clear of system insets without constraining page backgrounds.
class AppContent extends StatelessWidget {
  const AppContent({
    super.key,
    this.top = false,
    this.bottom = true,
    required this.child,
  });

  final bool top;
  final bool bottom;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      top: top,
      bottom: bottom,
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: 840),
          child: SizedBox.expand(child: child),
        ),
      ),
    );
  }
}
