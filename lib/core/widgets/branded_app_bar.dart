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
  final double toolbarHeight;
  final bool showDeliveryAddress;

  const BrandedAppBar({
    super.key,
    this.trailingActions = const [],
    this.leading,
    this.toolbarHeight = 116,
    this.showDeliveryAddress = false,
  }) : assert(toolbarHeight >= 116);

  /// Shells must pass this height so Scaffold reserves room for enlarged text.
  /// Bound growth in short windows to preserve space for screen content.
  static double heightFor(BuildContext context, {bool withDeliveryAddress = false}) {
    final media = MediaQuery.of(context);
    final baseHeight = withDeliveryAddress ? 124.0 : 116.0;
    final maxHeight = ((media.size.height - media.viewPadding.vertical) / 2)
        .clamp(baseHeight, double.infinity);
    return (baseHeight * media.textScaler.scale(18) / 18).clamp(baseHeight, maxHeight);
  }

  @override
  Size get preferredSize => Size.fromHeight(toolbarHeight);

  static String _firstTwoWords(String name) =>
      name.trim().split(RegExp(r'\s+')).take(2).join(' ');

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: AppColors.transparent,
      elevation: 0,
      scrolledUnderElevation: 0,
      toolbarHeight: toolbarHeight,
      automaticallyImplyLeading: false,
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
      titleSpacing: 16,
      // AppBar otherwise clamps title scaling independently of the user's setting.
      title: IconButtonTheme(
        data: IconButtonThemeData(
          style: (IconButtonTheme.of(context).style ?? const ButtonStyle())
              .copyWith(
                minimumSize: const WidgetStatePropertyAll(Size.square(48)),
                visualDensity: VisualDensity.standard,
                tapTargetSize: MaterialTapTargetSize.padded,
              ),
        ),
        child: MediaQuery(
          data: MediaQuery.of(context),
          child: SizedBox(
            height: toolbarHeight,
            child: LayoutBuilder(
              builder: (context, constraints) {
                final storage = getIt<StorageService>();
                return ListenableBuilder(
                  listenable: storage,
                  builder: (context, _) {
                final address = storage.getAddress();
                final areaName = storage.isOtherServiceArea
                    ? (storage.getSuggestedAreaName()?.trim().isNotEmpty == true
                        ? storage.getSuggestedAreaName()!.trim()
                        : 'أخرى')
                    : storage.getServiceAreaName()?.trim();
                final cleanAddress = address?.trim() ?? '';
                final deliveryAddress = [
                  if (areaName != null && areaName.isNotEmpty) areaName,
                  if (cleanAddress.isNotEmpty) cleanAddress,
                ].join(' - ');
                final displayLocation =
                    deliveryAddress.isNotEmpty ? deliveryAddress : 'مدينة بيلا';
                final headerContent = Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Row(
                      children: [
                        if (leading != null) ...[
                          leading!,
                          const SizedBox(width: 4),
                        ],
                        ClipRRect(
                          borderRadius: BorderRadius.circular(8),
                          child: Image.asset(
                            'assets/images/logo.webp',
                            width: 28,
                            height: 28,
                            fit: BoxFit.cover,
                          ),
                        ),
                        const SizedBox(width: 8),
                        const Text(
                          'ع السريع بيلا',
                          softWrap: false,
                          style: TextStyle(
                            fontFamily: 'Cairo',
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppColors.brand,
                          ),
                        ),
                        const Spacer(),
                        Row(
                          mainAxisSize: MainAxisSize.min,
                          children: trailingActions,
                        ),
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      'مرحباً، ${_firstTwoWords(getIt<StorageService>().getFullName() ?? '')}',
                      overflow: TextOverflow.visible,
                      softWrap: true,
                      maxLines: null,
                      style: const TextStyle(
                        fontFamily: 'Cairo',
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: AppColors.textSecondary,
                      ),
                    ),
                    if (showDeliveryAddress) ...[
                      const SizedBox(height: 4),
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.primaryDark,
                          borderRadius: BorderRadius.circular(20),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.location_on_rounded,
                              size: 13,
                              color: AppColors.white,
                            ),
                            const SizedBox(width: 4),
                            Flexible(
                              child: Text(
                                'التوصيل إلى: $displayLocation',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: const TextStyle(
                                  fontFamily: 'Cairo',
                                  fontSize: 11,
                                  fontWeight: FontWeight.bold,
                                  color: AppColors.white,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                );
                return Align(
                  alignment: Alignment.topCenter,
                  child: SingleChildScrollView(
                    primary: false,
                    child: Padding(
                      padding: const EdgeInsets.only(top: 2),
                      child: headerContent,
                    ),
                  ),
                );
                  },
                );
              },
            ),
          ),
        ),
      ),
      centerTitle: false,
    );
  }
}
