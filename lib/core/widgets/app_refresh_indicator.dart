import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

/// An iOS-style refresh scroll view on every platform.
///
/// Supply content slivers, not nested scroll views. [padding] applies only to
/// the content, leaving the refresh control at the top of the viewport.
class AppRefreshIndicator extends StatelessWidget {
  final Future<void> Function() onRefresh;
  final List<Widget> slivers;
  final ScrollController? controller;
  final EdgeInsetsGeometry padding;
  final Color color;

  const AppRefreshIndicator({
    super.key,
    required this.onRefresh,
    required this.slivers,
    this.controller,
    this.padding = EdgeInsets.zero,
    this.color = AppColors.primaryDark,
  });

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      controller: controller,
      physics: const BouncingScrollPhysics(
        parent: AlwaysScrollableScrollPhysics(),
      ),
      scrollBehavior: ScrollConfiguration.of(
        context,
      ).copyWith(overscroll: false),
      slivers: [
        CupertinoSliverRefreshControl(
          onRefresh: onRefresh,
          builder: (context, state, pulledExtent, triggerDistance, extent) {
            return Semantics(
              label: MaterialLocalizations.of(
                context,
              ).refreshIndicatorSemanticLabel,
              child: ColorFiltered(
                // Tint the stock builder without changing its tick reveal,
                // opacity, or retraction animation.
                colorFilter: ColorFilter.mode(color, BlendMode.srcIn),
                child: CupertinoSliverRefreshControl.buildRefreshIndicator(
                  context,
                  state,
                  pulledExtent,
                  triggerDistance,
                  extent,
                ),
              ),
            );
          },
        ),
        SliverPadding(
          padding: padding,
          sliver: SliverMainAxisGroup(slivers: slivers),
        ),
      ],
    );
  }
}
