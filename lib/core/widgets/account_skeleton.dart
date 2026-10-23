import 'package:flutter/material.dart';

import 'shimmer.dart';

/// Loading placeholder that mirrors the account header, grouped cards and
/// action buttons.
class AccountSkeleton extends StatelessWidget {
  const AccountSkeleton({
    super.key,
    this.sectionCount = 2,
    this.actionCount = 2,
  });

  final int sectionCount;
  final int actionCount;

  @override
  Widget build(BuildContext context) {
    return AppShimmer(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 16, 20, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const ShimmerBox(height: 92, borderRadius: 16),
            const SizedBox(height: 20),
            for (var section = 0; section < sectionCount; section++) ...[
              if (section > 0) const SizedBox(height: 20),
              const ShimmerBox(width: 90, height: 13, borderRadius: 4),
              const SizedBox(height: 8),
              for (var row = 0; row < 3; row++) ...[
                if (row > 0) const SizedBox(height: 2),
                const ShimmerBox(height: 58, borderRadius: 12),
              ],
            ],
            const SizedBox(height: 20),
            for (var action = 0; action < actionCount; action++) ...[
              if (action > 0) const SizedBox(height: 12),
              const ShimmerBox(height: 52, borderRadius: 12),
            ],
          ],
        ),
      ),
    );
  }
}
