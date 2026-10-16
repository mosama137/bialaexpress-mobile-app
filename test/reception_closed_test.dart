import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tawseel/core/services/coverage_controller.dart';

/// A genuine closed-reception rejection is the order-reception guard's 503
/// with UNAVAILABLE_CAPTAINS; the stale mislabelling this retry path guards
/// against arrives as a 500 with the same code.
DioException _captainsError(int statusCode) => DioException(
      requestOptions: RequestOptions(path: '/order/client'),
      response: Response(
        requestOptions: RequestOptions(path: '/order/client'),
        statusCode: statusCode,
        data: const <String, dynamic>{
          'success': false,
          'error': 'UNAVAILABLE_CAPTAINS',
          'message': 'closed',
        },
      ),
      type: DioExceptionType.badResponse,
    );

void main() {
  test(
    '503 UNAVAILABLE_CAPTAINS maps to receptionClosed for the full-screen message',
    () {
      expect(
        CoverageController.statusForError(_captainsError(503)),
        CoverageStatus.receptionClosed,
      );
    },
  );

  test('500 UNAVAILABLE_CAPTAINS stays unmapped for the stale retry', () {
    expect(CoverageController.statusForError(_captainsError(500)), isNull);
  });

  test('receptionClosed is not an allowed ordering decision', () {
    expect(
      const CoverageDecision(CoverageStatus.receptionClosed, 1).allowed,
      isFalse,
    );
    expect(
      CoverageStatus.receptionClosed.message,
      contains('نعتذر عن استقبال طلبك'),
    );
  });
}
