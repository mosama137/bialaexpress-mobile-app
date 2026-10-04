import 'package:flutter/material.dart';

/// Keeps checkout actions visible when there is room, and scrolls them with the
/// form in short windows. Insets and readable width belong to the scaffold.
class CheckoutLayout extends StatefulWidget {
  const CheckoutLayout({
    super.key,
    required this.content,
    required this.footer,
    this.controller,
    this.padding = const EdgeInsets.all(16),
  });

  final Widget content;
  final Widget footer;
  final ScrollController? controller;
  final EdgeInsetsGeometry padding;

  @override
  State<CheckoutLayout> createState() => _CheckoutLayoutState();
}

class _CheckoutLayoutState extends State<CheckoutLayout> {
  final _internalController = ScrollController();
  bool? _shortWindow;

  ScrollController get _controller => widget.controller ?? _internalController;

  @override
  void dispose() {
    _internalController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final shortWindow =
            constraints.maxHeight <
            480 * MediaQuery.textScalerOf(context).scale(16) / 16;
        final controller = _controller;
        if (_shortWindow != null &&
            _shortWindow != shortWindow &&
            controller.hasClients) {
          final offset = controller.offset;
          // The two viewports have separate positions even when sharing a
          // controller. Transfer only on a mode change, after the new extents exist.
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (!mounted ||
                _shortWindow != shortWindow ||
                _controller != controller ||
                !controller.hasClients) {
              return;
            }
            final position = controller.position;
            position.jumpTo(
              offset
                  .clamp(position.minScrollExtent, position.maxScrollExtent)
                  .toDouble(),
            );
          });
        }
        _shortWindow = shortWindow;

        // Keep both scroll views and the form at the same element-tree positions
        // across resizes, preserving focus, validation and dropdown state.
        return SingleChildScrollView(
          controller: shortWindow ? controller : null,
          primary: false,
          physics: shortWindow ? null : const NeverScrollableScrollPhysics(),
          child: SizedBox(
            height: shortWindow ? null : constraints.maxHeight,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Flexible(
                  flex: shortWindow ? 0 : 1,
                  fit: shortWindow ? FlexFit.loose : FlexFit.tight,
                  child: SingleChildScrollView(
                    controller: shortWindow ? null : controller,
                    primary: false,
                    physics: shortWindow
                        ? const NeverScrollableScrollPhysics()
                        : null,
                    padding: widget.padding,
                    child: widget.content,
                  ),
                ),
                widget.footer,
              ],
            ),
          ),
        );
      },
    );
  }
}
