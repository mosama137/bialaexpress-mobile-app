import 'dart:async';
import 'dart:io';

import 'package:dio/dio.dart';
import '../services/coverage_controller.dart';
import 'installed_app_headers.dart';

/// True when [error] represents a network/transport failure (no route, DNS,
/// TLS drop, connection reset, or timeout) as opposed to an HTTP error response
/// from the backend.
bool isNetworkTransportError(Object error) {
  if (error is SocketException ||
      error is HandshakeException ||
      error is HttpException ||
      error is TimeoutException) {
    return true;
  }
  if (error is DioException) {
    if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
      return true;
    }
    if (error.type == DioExceptionType.unknown) {
      final inner = error.error;
      return inner is SocketException ||
          inner is HandshakeException ||
          inner is HttpException ||
          inner is TimeoutException;
    }
  }
  return false;
}

/// Shared Dio-exception-to-Arabic-message mapping used across repositories.
/// Pass [fallbackMessage] to keep domain-specific generic fallbacks (e.g.
/// "تعذر تحميل الأسعار") when the server did not supply a specific message.
String mapDioError(Object error, {String? fallbackMessage}) {
  if (error is CoverageBlocked) return error.status.message;
  if (error is CoverageOrderCancelled) return 'تم إلغاء إرسال الطلب.';
  if (error is DioException) {
    if (error.error == InstalledAppHeaders.unavailableCode) {
      return InstalledAppHeaders.unavailableMessage;
    }
    final coverage = CoverageController.statusForError(error);
    if (coverage != null && coverage != CoverageStatus.offline) {
      return coverage.message;
    }
    if (isNetworkTransportError(error)) {
      return 'تحقق من اتصال الإنترنت';
    }
    final data = error.response?.data;
    final shippingMessage = switch (data is Map ? data['error'] : null) {
      'INTERNAL_SHIPMENTS_DISABLED' => 'الشحن الداخلي الجديد غير متاح حاليًا',
      'UNAVAILABLE_VEHICLE' =>
        'المركبة المختارة لم تعد متاحة. حدّث قائمة المركبات واختر من جديد.',
      'PRICING_UNAVAILABLE' => 'سعر الشحن الداخلي غير متاح حاليًا',
      'INVALID_BODY' =>
        'بيانات الطلب غير صالحة أو كبيرة جدًا. راجع البيانات واختصر العناوين والأوصاف.',
      'PROMO_USAGE_CONFLICT' =>
        'لا يمكن استخدام هذا الكود لهذا الحساب. راجع كود الخصم.',
      'INVALID_PROMOCODE' => 'كود الخصم غير صالح أو لم يعد متاحًا للاستخدام',
      'PROMO_LIMIT_REACHED' => 'وصلت للحد المسموح لاستخدام كود الخصم',
      'SHIPMENT_ALREADY_COMPLETED' =>
        'لا يمكن إلغاء الطلب أو تغيير الكابتن بعد توصيل إحدى الشحنات. حدّث حالة الطلب.',
      _ => null,
    };
    if (shippingMessage != null) return shippingMessage;
    final serverMessage = data is Map ? data['message'] as String? : null;
    if (serverMessage != null) return serverMessage;
  }
  return fallbackMessage ?? 'حدث خطأ غير متوقع، حاول مرة أخرى';
}
