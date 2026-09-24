import 'package:flutter/material.dart';

import '../theme/app_colors.dart';
import 'app_tour_controller.dart';

class AppTourHelpButton extends StatelessWidget {
  final AppTourController? controller;
  final bool enabled;

  const AppTourHelpButton({super.key, this.controller, this.enabled = true});

  @override
  Widget build(BuildContext context) {
    Widget button() => SizedBox(
      width: 48,
      height: 48,
      child: IconButton(
        tooltip: 'إعادة عرض الإرشادات',
        icon: const Icon(Icons.help_outline_rounded),
        color: AppColors.primaryDark,
        onPressed: enabled ? controller?.onReplay : null,
      ),
    );

    return controller == null
        ? button()
        : ListenableBuilder(
            listenable: controller!,
            builder: (_, _) => button(),
          );
  }
}
