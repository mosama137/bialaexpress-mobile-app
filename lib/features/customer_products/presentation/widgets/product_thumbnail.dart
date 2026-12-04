import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/cache/app_image_cache_manager.dart';
import '../../../../core/theme/app_colors.dart';
import '../../../../core/widgets/full_screen_image_viewer.dart';
import '../../../customer_shop/presentation/shop_categories.dart';

Future<void> precacheProductImage(String? imageUrl) async {
  final url = imageUrl?.trim();
  if (url == null || url.isEmpty) return;

  try {
    final cacheManager = AppImageCacheManager.active;
    final cached = await cacheManager.getFileFromCache(url);
    if (cached != null) return;
    await cacheManager.downloadFile(url);
  } catch (_) {
    return;
  }
}

class ProductThumbnail extends StatelessWidget {
  final String? imageUrl;
  final String? category;
  final double? size;
  final double? width;
  final double? height;
  final double borderRadius;
  final BoxFit fit;
  final bool enableFullScreenOnTap;
  final String? fullScreenTitle;

  const ProductThumbnail({
    super.key,
    required this.imageUrl,
    required this.category,
    this.size = 40,
    this.width,
    this.height,
    this.borderRadius = 10,
    this.fit = BoxFit.contain,
    this.enableFullScreenOnTap = false,
    this.fullScreenTitle,
  });

  @override
  Widget build(BuildContext context) {
    final url = imageUrl?.trim();
    final hasImage = url != null && url.isNotEmpty;

    final targetWidth = width ?? size;
    final targetHeight = height ?? size;
    final dpr = MediaQuery.devicePixelRatioOf(context);
    final cacheWidth =
        targetWidth != null && targetWidth.isFinite && targetWidth > 0
            ? (targetWidth * dpr).round().clamp(48, 800)
            : null;
    final cacheHeight =
        targetHeight != null && targetHeight.isFinite && targetHeight > 0
            ? (targetHeight * dpr).round().clamp(48, 800)
            : null;

    final child = ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: Container(
        width: targetWidth,
        height: targetHeight,
        color: AppColors.white,
        child: hasImage
            ? CachedNetworkImage(
                imageUrl: url,
                width: targetWidth,
                height: targetHeight,
                memCacheWidth: cacheWidth,
                memCacheHeight: cacheHeight,
                fit: fit,
                placeholder: (context, url) => _fallback(targetWidth, targetHeight),
                errorWidget: (context, url, error) => _fallback(targetWidth, targetHeight),
              )
            : _fallback(targetWidth, targetHeight),
      ),
    );

    if (!hasImage || !enableFullScreenOnTap) {
      return child;
    }

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: () => showFullScreenImage(
        context,
        url,
        title: fullScreenTitle,
      ),
      child: child,
    );
  }

  Widget _fallback([double? w, double? h]) {
    final meta = shopCategoryMetaFor(category ?? '');
    final svg = meta?.svg;
    final fallbackDim = ((w ?? h ?? size ?? 40) * 0.55).clamp(20.0, 60.0);

    return Container(
      color: AppColors.white,
      child: Center(
        child: svg != null
            ? SvgPicture.asset(
                svg,
                width: fallbackDim,
                height: fallbackDim,
              )
            : Icon(
                meta?.icon ?? Icons.shopping_basket_outlined,
                size: fallbackDim,
                color: AppColors.primaryDark,
              ),
      ),
    );
  }
}
