import 'dart:io';

import 'package:dio/dio.dart';

import '../../../core/di/injection.dart';
import '../../../core/network/api_client.dart';
import '../../../core/network/api_endpoints.dart';
import '../../../core/network/result.dart';

/// Uploads a customer's prescription image via multipart/form-data.
/// Extracted from [ShopCubit] to keep transport/file I/O out of presentation.
class PrescriptionUploadService {
  const PrescriptionUploadService();

  Future<Result<String>> upload(
    String filePath, {
    ApiClient? apiClient,
  }) async {
    try {
      final file = File(filePath);
      if (!await file.exists()) {
        return const Failure('تعذر العثور على ملف الصورة المحدد');
      }

      final lower = filePath.toLowerCase();
      final DioMediaType mediaType;
      final String filename;
      if (lower.endsWith('.png')) {
        mediaType = DioMediaType('image', 'png');
        filename = 'prescription.png';
      } else if (lower.endsWith('.webp')) {
        mediaType = DioMediaType('image', 'webp');
        filename = 'prescription.webp';
      } else {
        mediaType = DioMediaType('image', 'jpeg');
        filename = 'prescription.jpg';
      }

      final formData = FormData.fromMap({
        'image': await MultipartFile.fromFile(
          filePath,
          filename: filename,
          contentType: mediaType,
        ),
      });

      final client = apiClient ?? getIt<ApiClient>();
      final response = await client.dio.post(
        ApiEndpoints.clientUploadPrescription,
        data: formData,
        options: Options(
          contentType: 'multipart/form-data',
          sendTimeout: const Duration(seconds: 30),
          receiveTimeout: const Duration(seconds: 30),
        ),
      );

      final data = response.data;
      if (data is Map && data['success'] == true) {
        final payload = data['data'];
        if (payload is Map && payload['imgUrl'] is String) {
          final imgUrl = (payload['imgUrl'] as String).trim();
          if (imgUrl.isNotEmpty) {
            return Success(imgUrl);
          }
        }
      }
      return const Failure('فشل رفع صورة الروشتة، حاول مرة أخرى');
    } on DioException catch (e) {
      if (e.type == DioExceptionType.cancel) {
        return const Failure('تم إلغاء رفع الصورة');
      }
      final status = e.response?.statusCode;
      if (status == 413) {
        return const Failure('حجم الصورة كبير جداً (الحد الأقصى 5 ميجابايت)');
      }
      if (status == 415 || status == 422) {
        return const Failure(
          'صيغة الصورة غير مدعومة، اختر صورة JPEG أو PNG أو WebP',
        );
      }
      if (status == 503) {
        return const Failure(
          'الخادم مشغول حالياً بمعالجة صور أخرى، حاول بعد لحظات',
        );
      }
      final msg = e.response?.data is Map
          ? e.response?.data['message']?.toString()
          : null;
      return Failure(msg ?? 'تعذر رفع صورة الروشتة، تحقق من اتصالك بالإنترنت');
    } catch (_) {
      return const Failure('حدث خطأ غير متوقع أثناء رفع صورة الروشتة');
    }
  }
}
