import 'package:flutter/material.dart';
import '../theme/app_colors.dart';

/// Wraps [child] with a looping shimmer sweep — drop a tree of [ShimmerBox]
/// placeholders inside it to build a screen's loading skeleton. No external
/// package: a `ShaderMask` painting a moving gradient over the (opaque)
/// child is enough, and keeps this dependency-free.
class AppShimmer extends StatefulWidget {
  final Widget child;

  const AppShimmer({super.key, required this.child});

  @override
  State<AppShimmer> createState() => _AppShimmerState();
}

class _AppShimmerState extends State<AppShimmer>
    with SingleTickerProviderStateMixin {
  late final _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return RepaintBoundary(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          return ShaderMask(
            blendMode: BlendMode.srcATop,
            shaderCallback: (bounds) {
              // Sweeps from off-screen-left to off-screen-right so the
              // highlight enters and exits smoothly instead of popping.
              final sweep = _controller.value * 2 - 1;
              return LinearGradient(
                begin: Alignment(sweep - 1, 0),
                end: Alignment(sweep, 0),
                colors: const [
                  AppColors.shimmerBase,
                  AppColors.shimmerHighlight,
                  AppColors.shimmerBase,
                ],
                stops: const [0.35, 0.5, 0.65],
              ).createShader(bounds);
            },
            child: child,
          );
        },
        child: widget.child,
      ),
    );
  }
}

/// One placeholder block of a skeleton — a plain rounded rect that
/// [AppShimmer] paints its moving gradient over.
class ShimmerBox extends StatelessWidget {
  final double? width;
  final double height;
  final double borderRadius;

  const ShimmerBox({
    super.key,
    this.width,
    required this.height,
    this.borderRadius = 8,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: width,
      height: height,
      decoration: BoxDecoration(
        color: AppColors.border,
        borderRadius: BorderRadius.circular(borderRadius),
      ),
    );
  }
}

/// Ensures a loading UI (a skeleton, a spinner) stays visible for at least
/// [minimumDelay] even if the real data arrives sooner — a fast response
/// otherwise flashes the skeleton for a frame or two, which reads as a
/// glitch rather than a loading state. If data takes longer, this has no
/// effect: the real loading state (from the cubit) still governs.
///
/// ```dart
/// class _MyScreenState extends State<MyScreen> with MinimumLoadingDelay {
///   @override
///   Widget build(BuildContext context) {
///     return BlocBuilder<MyCubit, MyState>(
///       builder: (context, state) {
///         if (state is MyLoading || !minimumDelayElapsed) {
///           return const MySkeleton();
///         }
///         ...
///       },
///     );
///   }
/// }
/// ```
mixin MinimumLoadingDelay<T extends StatefulWidget> on State<T> {
  Duration get minimumDelay => const Duration(milliseconds: 250);

  bool _minimumDelayElapsed = false;
  bool get minimumDelayElapsed => _minimumDelayElapsed;

  @override
  void initState() {
    super.initState();
    Future.delayed(minimumDelay, () {
      if (mounted) setState(() => _minimumDelayElapsed = true);
    });
  }
}
