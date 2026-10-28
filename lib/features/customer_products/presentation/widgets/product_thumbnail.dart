import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:flutter_svg/flutter_svg.dart';

import '../../../../core/theme/app_colors.dart';
import '../../../customer_shop/presentation/shop_categories.dart';

final _productImageCacheManager = DefaultCacheManager();

Future<void> precacheProductImage(String? imageUrl) async {
  final url = imageUrl?.trim();
  if (url == null || url.isEmpty) return;

  try {
    final cached = await _productImageCacheManager.getFileFromCache(url);
    if (cached != null) return;
    await _productImageCacheManager.downloadFile(url);
  } catch (_) {
    return;
  }
}

class ProductThumbnail extends StatelessWidget {
  final String? imageUrl;
  final String? category;
  final double size;
  final double borderRadius;

  const ProductThumbnail({
    super.key,
    required this.imageUrl,
    required this.category,
    this.size = 40,
    this.borderRadius = 10,
  });

  @override
  Widget build(BuildContext context) {
    final url = imageUrl?.trim();
    final hasImage = url != null && url.isNotEmpty;

    return ClipRRect(
      borderRadius: BorderRadius.circular(borderRadius),
      child: SizedBox(
        width: size,
        height: size,
        child: hasImage
            ? ColoredBox(
                color: AppColors.primaryFaintTint,
                child: CachedNetworkImage(
                  imageUrl: url,
                  width: size,
                  height: size,
                  fit: BoxFit.contain,
                  placeholder: (context, url) => _fallback(),
                  errorWidget: (context, url, error) => _fallback(),
                ),
              )
            : _fallback(),
      ),
    );
  }

  Widget _fallback() {
    final meta = shopCategoryMetaFor(category ?? '');
    final svg = meta?.svg;

    return ColoredBox(
      color: AppColors.primaryFaintTint,
      child: Center(
        child: svg != null
            ? SvgPicture.asset(
                svg,
                width: size * 0.55,
                height: size * 0.55,
              )
            : Icon(
                meta?.icon ?? Icons.shopping_basket_outlined,
                size: size * 0.55,
                color: AppColors.primaryDark,
              ),
      ),
    );
  }
}
