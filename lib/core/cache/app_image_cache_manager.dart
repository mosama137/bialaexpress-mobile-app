import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_cache_manager/flutter_cache_manager.dart';

/// Persistent high-capacity disk cache for product, store, and ad images.
///
/// The API stores uploaded images under immutable `<uuid>.webp` filenames, so
/// keeping them cached on disk for 30 days (up to 1000 objects) prevents daily
/// re-downloads even when Nginx sends a shorter `expires 1d` header.
class AppImageCacheManager extends CacheManager with ImageCacheManager {
  static const cacheKey = 'tawseel_image_cache';
  static const defaultStalePeriod = Duration(days: 30);
  static const defaultMaxObjects = 1000;

  static final RegExp _immutableUuidWebp = RegExp(
    r'/[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}\.webp$',
    caseSensitive: false,
  );

  static AppImageCacheManager? _instance;

  static AppImageCacheManager get instance =>
      _instance ??= AppImageCacheManager._();

  /// Uses [CachedNetworkImageProvider.defaultCacheManager] so [installAsDefault]
  /// wires every image widget in production while widget tests mocking
  /// `defaultCacheManager` continue to work seamlessly.
  static BaseCacheManager get active =>
      CachedNetworkImageProvider.defaultCacheManager;

  /// Installs this cache manager as the default for every [CachedNetworkImage]
  /// across the app.
  static void installAsDefault() {
    CachedNetworkImageProvider.defaultCacheManager = instance;
  }

  /// Whether [url] points to an immutable content-addressed UUID WebP image.
  @visibleForTesting
  static bool isImmutableImageUrl(String url) {
    final uri = Uri.tryParse(url);
    if (uri == null) return false;
    return _immutableUuidWebp.hasMatch(uri.path);
  }

  AppImageCacheManager._()
      : super(
          Config(
            cacheKey,
            stalePeriod: defaultStalePeriod,
            maxNrOfCacheObjects: defaultMaxObjects,
            fileService: _ImmutableImageFileService(
              minValidity: defaultStalePeriod,
            ),
          ),
        );
}

class _ImmutableImageFileService extends FileService {
  _ImmutableImageFileService({
    required this.minValidity,
    FileService? inner,
  }) : _inner = inner ?? HttpFileService();

  final Duration minValidity;
  final FileService _inner;

  @override
  Future<FileServiceResponse> get(
    String url, {
    Map<String, String>? headers,
  }) async {
    final response = await _inner.get(url, headers: headers);
    if (!AppImageCacheManager.isImmutableImageUrl(url)) {
      return response;
    }
    return _ExtendedValidityResponse(response, minValidity: minValidity);
  }
}

class _ExtendedValidityResponse implements FileServiceResponse {
  _ExtendedValidityResponse(this._inner, {required this.minValidity});

  final FileServiceResponse _inner;
  final Duration minValidity;

  @override
  Stream<List<int>> get content => _inner.content;

  @override
  int? get contentLength => _inner.contentLength;

  @override
  String? get eTag => _inner.eTag;

  @override
  String get fileExtension => _inner.fileExtension;

  @override
  int get statusCode => _inner.statusCode;

  @override
  DateTime get validTill {
    final innerValidTill = _inner.validTill;
    final floor = DateTime.now().add(minValidity);
    return innerValidTill.isAfter(floor) ? innerValidTill : floor;
  }
}
