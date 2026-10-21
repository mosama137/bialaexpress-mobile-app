import 'package:dio/dio.dart';
import '../services/coverage_controller.dart';
import 'installed_app_headers.dart';

/// Shared Dio-exception-to-Arabic-message mapping, previously duplicated
/// (near-identically) across several repositories' private `_mapError`
/// methods. Only the two flagship repositories are rewired to use this in
/// this change — the rest keep their own copies until a follow-up touches
/// them.
String mapDioError(Object error) {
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
    if (error.type == DioExceptionType.connectionError ||
        error.type == DioExceptionType.connectionTimeout ||
        error.type == DioExceptionType.receiveTimeout ||
        error.type == DioExceptionType.sendTimeout) {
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
  return 'حدث خطأ غير متوقع، حاول مرة أخرى';
}
