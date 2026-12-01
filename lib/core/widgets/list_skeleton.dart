import 'package:flutter/material.dart';

import 'shimmer.dart';

/// Generic shimmering list skeleton for loading stores, products, and similar lists.
class ListSkeleton extends StatelessWidget {
  const ListSkeleton({
    super.key,
    this.itemCount = 6,
    this.itemHeight = 72,
    this.padding = const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
    this.spacing = 12,
    this.borderRadius = 14,
  });

  final int itemCount;
  final double itemHeight;
  final EdgeInsetsGeometry padding;
  final double spacing;
  final double borderRadius;

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: ListView.separated(
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        padding: padding,
        itemCount: itemCount,
        separatorBuilder: (_, _) => SizedBox(height: spacing),
        itemBuilder: (_, _) => ShimmerBox(
          height: itemHeight,
          borderRadius: borderRadius,
        ),
      ),
    );
  }
}
