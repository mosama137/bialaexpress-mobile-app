import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:package_info_plus_platform_interface/package_info_platform_interface.dart';

/// Lazy, shared by both transports. Failed native reads are retried next time,
/// never converted to a pubspec version or allowed to prevent app startup.
class InstalledAppHeaders extends Interceptor {
  InstalledAppHeaders({PackageInfoPlatform? reader})
    : _reader = reader ?? PackageInfoPlatform.instance;
  final PackageInfoPlatform _reader;
  static const unavailableCode = 'APP_METADATA_UNAVAILABLE';
  static const unavailableMessage =
      'تعذر قراءة إصدار التطبيق. حاول مرة أخرى أو أعد تشغيل التطبيق.';
  Future<Map<String, String>?>? _metadata;

  Future<Map<String, String>?> _load() async {
    // PackageInfo.fromPlatform caches even an invalid successful native result.
    // Read uncached native data; only validated headers are cached here.
    try {
      final info = await _reader.getAll().timeout(const Duration(seconds: 3));
      if (!RegExp(r'^\d+\.\d+\.\d+$').hasMatch(info.version) ||
          !RegExp(r'^\d+$').hasMatch(info.buildNumber)) {
        return null;
      }
      return {'x-app-version': info.version, 'x-app-build': info.buildNumber};
    } catch (_) {
      // A resolved failure can be shared across Dio's separate error zones.
      return null;
    }
  }

  @override
  void onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    try {
      await inject(options);
      handler.next(options);
    } on DioException catch (error) {
      handler.reject(error);
    }
  }

  Future<void> inject(RequestOptions options) async {
    final platform = switch (defaultTargetPlatform) {
      TargetPlatform.android when !kIsWeb => 'android',
      TargetPlatform.iOS when !kIsWeb => 'ios',
      _ => null,
    };
    if (platform == null) return;
    options.headers['x-app-kind'] = 'mobile';
    options.headers['x-app-platform'] = platform;
    final pending = _metadata ??= _load();
    final headers = await pending;
    if (headers == null) {
      if (identical(_metadata, pending)) _metadata = null;
      options.headers.remove('x-app-version');
      options.headers.remove('x-app-build');
      // Sending incomplete metadata could produce a sticky server update gate
      // for a transient native failure. Keep it local and retryable instead.
      throw DioException(
        requestOptions: options,
        error: unavailableCode,
        message: unavailableMessage,
      );
    }
    options.headers.addAll(headers);
  }
}
