import 'package:flutter/material.dart';
import '../theme/app_colors.dart';
import 'app_content.dart';

/// A [Scaffold] with a soft green ambient wash that starts from the very
/// top of the screen — behind the status bar and app bar, not just within
/// the body — so the header reads as part of the same surface as the
/// content instead of sitting on it as a flat white bar.
///
/// The passed-in [appBar] must set `backgroundColor: AppColors.transparent`
/// (and usually `elevation: 0`) for the wash to show through it. Material 3's
/// default app bar `surfaceTintColor` is overridden to transparent via an
/// [AppBarTheme] here — otherwise it animates in after the first frame and
/// visibly darkens the flat colors above.
class GradientScaffold extends StatelessWidget {
  final PreferredSizeWidget? appBar;
  final Widget body;
  final Widget? bottomNavigationBar;

  const GradientScaffold({
    super.key,
    this.appBar,
    required this.body,
    this.bottomNavigationBar,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [AppColors.primaryLightTint, AppColors.white],
          stops: [0.0, 0.22],
        ),
      ),
      child: Theme(
        data: Theme.of(context).copyWith(
          appBarTheme: Theme.of(
            context,
          ).appBarTheme.copyWith(surfaceTintColor: AppColors.transparent),
        ),
        child: Scaffold(
          backgroundColor: AppColors.transparent,
          appBar: appBar,
          body: AppContent(top: appBar == null, child: body),
          bottomNavigationBar: bottomNavigationBar,
        ),
      ),
    );
  }
}
