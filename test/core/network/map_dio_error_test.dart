import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/network/map_dio_error.dart';

void main() {
  group('mapDioError', () {
    test('connection error maps to Arabic connectivity message', () {
      final error = DioException(
        requestOptions: RequestOptions(path: '/x'),
        type: DioExceptionType.connectionError,
      );
      expect(mapDioError(error), 'تحقق من اتصال الإنترنت');
    });

    test('connection timeout maps to Arabic connectivity message', () {
      final error = DioException(
        requestOptions: RequestOptions(path: '/x'),
        type: DioExceptionType.connectionTimeout,
      );
      expect(mapDioError(error), 'تحقق من اتصال الإنترنت');
    });

    test('server message is surfaced verbatim when present', () {
      final error = DioException(
        requestOptions: RequestOptions(path: '/x'),
        type: DioExceptionType.badResponse,
        response: Response(
          requestOptions: RequestOptions(path: '/x'),
          statusCode: 400,
          data: {'success': false, 'message': 'رسالة من السيرفر'},
        ),
      );
      expect(mapDioError(error), 'رسالة من السيرفر');
    });

    test('non-Dio error falls back to generic Arabic message', () {
      expect(mapDioError(Exception('boom')), 'حدث خطأ غير متوقع، حاول مرة أخرى');
    });

    test('Dio error with no server message falls back to generic Arabic message', () {
      final error = DioException(
        requestOptions: RequestOptions(path: '/x'),
        type: DioExceptionType.badResponse,
        response: Response(requestOptions: RequestOptions(path: '/x'), statusCode: 500, data: null),
      );
      expect(mapDioError(error), 'حدث خطأ غير متوقع، حاول مرة أخرى');
    });
  });
}
