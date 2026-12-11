import 'package:flutter/material.dart';

/// Keeps checkout actions visible when there is room, and scrolls them with the
/// form in short windows. Insets and readable width belong to the scaffold.
class CheckoutLayout extends StatefulWidget {
  const CheckoutLayout({
    super.key,
    required Widget content,
    required this.footer,
    this.controller,
    this.padding = const EdgeInsets.all(16),
  }) : _content = content,
       _slivers = null;

  /// Sliver-based layout enabling true lazy viewport virtualization (e.g.
  /// `SliverGrid` / `SliverList`) without `shrinkWrap: true`.
  const CheckoutLayout.slivers({
    super.key,
    required List<Widget> slivers,
    required this.footer,
    this.controller,
    this.padding = const EdgeInsets.all(16),
  }) : _content = null,
       _slivers = slivers;

  final Widget? _content;
  final List<Widget>? _slivers;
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
        final slivers = widget._slivers;
        if (slivers != null) {
          _shortWindow = shortWindow;
          // Keep the CustomScrollView and its sliver tree at identical element
          // positions across short/tall transitions so form fields and focus
          // remain intact when the soft keyboard opens or the window resizes.
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: CustomScrollView(
                  controller: controller,
                  primary: false,
                  slivers: [
                    SliverPadding(
                      padding: widget.padding,
                      sliver: SliverMainAxisGroup(slivers: slivers),
                    ),
                    if (shortWindow) SliverToBoxAdapter(child: widget.footer),
                  ],
                ),
              ),
              if (!shortWindow) widget.footer,
            ],
          );
        }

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
                    child: widget._content!,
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
