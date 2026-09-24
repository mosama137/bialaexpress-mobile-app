import 'package:flutter/material.dart';
import '../di/injection.dart';
import '../services/storage_service.dart';
import '../theme/app_colors.dart';

/// Branded hero app bar — logo/name row on top, greeting row below, with the
/// same soft-green blurred-circle motif used on login/register/splash.
/// Shared by the customer and driver home screens so both carry the same
/// brand identity.
class BrandedAppBar extends StatelessWidget implements PreferredSizeWidget {
  final List<Widget> trailingActions;
  final Widget? leading;

  const BrandedAppBar({
    super.key,
    this.trailingActions = const [],
    this.leading,
  });

  static const double _height = 116;

  @override
  Size get preferredSize => const Size.fromHeight(_height);

  static String _firstTwoWords(String name) =>
      name.trim().split(RegExp(r'\s+')).take(2).join(' ');

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: AppColors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: _height,
      automaticallyImplyLeading: false,
      leading: leading,
      leadingWidth: leading == null ? null : 48,
      flexibleSpace: Stack(
        children: [
          Container(
            decoration: const BoxDecoration(
              gradient: LinearGradient(
                colors: [AppColors.primaryGlow, AppColors.white],
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
              ),
            ),
          ),
          Positioned(
            top: -30,
            right: -20,
            child: Container(
              width: 90,
              height: 90,
              decoration: BoxDecoration(
                color: AppColors.primaryShadow.withAlpha(140),
                shape: BoxShape.circle,
              ),
            ),
          ),
        ],
      ),
      titleSpacing: leading == null ? 16 : 8,
      title: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment: MainAxisAlignment.center,
        children: [
          FittedBox(
            fit: BoxFit.scaleDown,
            alignment: AlignmentDirectional.centerStart,
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                ClipRRect(
                  borderRadius: BorderRadius.circular(10),
                  child: Image.asset(
                    'assets/images/logo.png',
                    width: 34,
                    height: 34,
                    fit: BoxFit.cover,
                  ),
                ),
                const SizedBox(width: 8),
                const Text(
                  'ع السريع بيلا',
                  style: TextStyle(
                    fontFamily: 'Cairo',
                    fontSize: 18,
                    fontWeight: FontWeight.bold,
                    color: AppColors.brand,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 4),
          Text(
            'مرحباً، ${_firstTwoWords(getIt<StorageService>().getFullName() ?? '')}',
            overflow: TextOverflow.ellipsis,
            maxLines: 1,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
      centerTitle: false,
      actions: [...trailingActions, const SizedBox(width: 8)],
    );
  }
}
