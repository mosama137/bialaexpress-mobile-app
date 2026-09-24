import 'package:dio/dio.dart';

/// Shared Dio-exception-to-Arabic-message mapping, previously duplicated
/// (near-identically) across several repositories' private `_mapError`
/// methods. Only the two flagship repositories are rewired to use this in
/// this change — the rest keep their own copies until a follow-up touches
/// them.
String mapDioError(Object error) {
  if (error is DioException) {
    if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return 'تحقق من اتصال الإنترنت';
    }
    final data = error.response?.data;
    final serverMessage = data is Map ? data['message'] as String? : null;
    if (serverMessage != null) return serverMessage;
  }
  return 'حدث خطأ غير متوقع، حاول مرة أخرى';
}
