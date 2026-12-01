import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';
import 'package:share_plus/share_plus.dart';

import '../theme/app_colors.dart';
import 'app_snackbar.dart';

Future<void> shareNetworkImageFile(
  BuildContext context,
  String imageUrl, {
  String? title,
}) async {
  try {
    final file = await DefaultCacheManager().getSingleFile(imageUrl);
    await SharePlus.instance.share(
      ShareParams(
        files: [XFile(file.path, mimeType: 'image/webp')],
        text: title,
      ),
    );
  } catch (_) {
    if (!context.mounted) return;
    AppSnackbar.error(context, 'تعذر تحميل الصورة للمشاركة، حاول مرة أخرى');
  }
}

Future<void> showFullScreenImage(
  BuildContext context,
  String imageUrl, {
  String? title,
}) {
  return Navigator.of(context, rootNavigator: true).push<void>(
    MaterialPageRoute<void>(
      fullscreenDialog: true,
      builder: (_) => FullScreenImageViewer(
        imageUrl: imageUrl,
        title: title,
      ),
    ),
  );
}

class FullScreenImageViewer extends StatefulWidget {
  final String imageUrl;
  final String? title;

  const FullScreenImageViewer({
    super.key,
    required this.imageUrl,
    this.title,
  });

  @override
  State<FullScreenImageViewer> createState() => _FullScreenImageViewerState();
}

class _FullScreenImageViewerState extends State<FullScreenImageViewer> {
  final _transformationController = TransformationController();
  Offset? _doubleTapDetailsPosition;
  int _retryVersion = 0;
  bool _isSharing = false;

  @override
  void dispose() {
    _transformationController.dispose();
    super.dispose();
  }

  void _handleDoubleTap() {
    if (_transformationController.value != Matrix4.identity()) {
      _transformationController.value = Matrix4.identity();
      return;
    }
    final position = _doubleTapDetailsPosition;
    if (position == null) {
      _transformationController.value = Matrix4.diagonal3Values(2.5, 2.5, 1.0);
      return;
    }
    const scale = 2.5;
    _transformationController.value = Matrix4.identity()
      ..translateByDouble(
        -position.dx * (scale - 1),
        -position.dy * (scale - 1),
        0,
        1,
      )
      ..scaleByDouble(scale, scale, 1.0, 1.0);
  }

  Future<void> _retry() async {
    await CachedNetworkImage.evictFromCache(widget.imageUrl);
    if (!mounted) return;
    setState(() => _retryVersion++);
  }

  Future<void> _shareImage() async {
    if (_isSharing) return;
    setState(() => _isSharing = true);
    await shareNetworkImageFile(
      context,
      widget.imageUrl,
      title: widget.title,
    );
    if (!mounted) return;
    setState(() => _isSharing = false);
  }

  @override
  Widget build(BuildContext context) {
    return Directionality(
      textDirection: TextDirection.rtl,
      child: Scaffold(
        backgroundColor: Colors.black,
        appBar: AppBar(
          backgroundColor: Colors.black,
          foregroundColor: Colors.white,
          elevation: 0,
          centerTitle: true,
          title: Text(
            widget.title?.trim().isNotEmpty == true ? widget.title! : 'عرض الصورة',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontFamily: 'Cairo',
              fontSize: 16,
              fontWeight: FontWeight.bold,
              color: Colors.white,
            ),
          ),
          leading: IconButton(
            tooltip: 'إغلاق',
            icon: const Icon(Icons.close_rounded),
            onPressed: () => Navigator.of(context).pop(),
          ),
          actions: [
            if (_isSharing)
              const Padding(
                padding: EdgeInsets.symmetric(horizontal: 14),
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                ),
              )
            else
              IconButton(
                tooltip: 'مشاركة الصورة',
                icon: const Icon(Icons.share_rounded),
                onPressed: _shareImage,
              ),
          ],
        ),
        body: SafeArea(
          child: Center(
            child: GestureDetector(
              onDoubleTapDown: (details) => _doubleTapDetailsPosition = details.localPosition,
              onDoubleTap: _handleDoubleTap,
              child: InteractiveViewer(
                transformationController: _transformationController,
                minScale: 1.0,
                maxScale: 5.0,
                clipBehavior: Clip.none,
                child: SizedBox.expand(
                  child: CachedNetworkImage(
                    key: ValueKey('${widget.imageUrl}#$_retryVersion'),
                    imageUrl: widget.imageUrl,
                    fit: BoxFit.contain,
                    placeholder: (context, url) => const Center(
                      child: CircularProgressIndicator(color: Colors.white),
                    ),
                    errorWidget: (context, url, error) => Center(
                      child: Padding(
                        padding: const EdgeInsets.all(24),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.broken_image_outlined,
                              color: Colors.white70,
                              size: 48,
                            ),
                            const SizedBox(height: 12),
                            const Text(
                              'تعذر تحميل الصورة. تأكد من اتصالك بالإنترنت أو أن الصورة لم تنته صلاحيتها.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontFamily: 'Cairo',
                                fontSize: 13,
                                color: Colors.white70,
                              ),
                            ),
                            const SizedBox(height: 14),
                            ElevatedButton.icon(
                              onPressed: _retry,
                              style: ElevatedButton.styleFrom(
                                backgroundColor: AppColors.primaryDark,
                                foregroundColor: Colors.white,
                              ),
                              icon: const Icon(Icons.refresh_rounded, size: 18),
                              label: const Text(
                                'إعادة المحاولة',
                                style: TextStyle(
                                  fontFamily: 'Cairo',
                                  fontWeight: FontWeight.bold,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
