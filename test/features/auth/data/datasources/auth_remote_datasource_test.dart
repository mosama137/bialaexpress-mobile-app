import 'dart:convert';
import 'dart:typed_data';
import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tawseel/core/network/api_client.dart';
import 'package:tawseel/core/network/result.dart';
import 'package:tawseel/core/services/fcm_service.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/features/auth/data/datasources/auth_remote_datasource.dart';
import 'package:tawseel/features/auth/data/repositories/auth_repository_impl.dart';
import 'package:tawseel/features/auth/domain/entities/otp_result.dart';

class MockApiClient extends Mock implements ApiClient {}

class MockFcm extends Mock implements FcmService {}

class MockStorage extends Mock implements StorageService {}

class RecordingAdapter implements HttpClientAdapter {
  final requests = <RequestOptions>[];
  int status = 200;
  Map<String, dynamic> body = {'success': true, 'data': null};
  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return ResponseBody.fromString(
      jsonEncode(body),
      status,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
        'retry-after': ['120'],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

Map<String, dynamic> session({String? address}) => {
  'nextStep': 'HOME',
  'accesstoken': 'access',
  'refreshtoken': 'refresh',
  'expiresIn': 900,
  'user': {
    'userId': 1,
    'fullName': 'Name',
    'phoneNumber': '01000000000',
    'address': address,
    'role': 'USER',
    'fcmToken': null,
    'isActive': true,
    'isVerified': true,
  },
};

void main() {
  late Dio dio;
  late RecordingAdapter adapter;
  late AuthRemoteDataSourceImpl remote;
  late MockFcm fcm;
  late MockStorage storage;
  setUp(() {
    adapter = RecordingAdapter();
    dio = Dio(
      BaseOptions(
        baseUrl: 'https://example.invalid',
        receiveTimeout: const Duration(seconds: 15),
      ),
    )..httpClientAdapter = adapter;
    final api = MockApiClient();
    fcm = MockFcm();
    storage = MockStorage();
    when(() => storage.getDeviceId()).thenAnswer(
      (_) async => '123e4567-e89b-42d3-a456-426614174000',
    );
    when(() => api.dio).thenReturn(dio);
    remote = AuthRemoteDataSourceImpl(api, fcm, storage);
  });
  tearDown(() => dio.close(force: true));

  test('request uses mobile phone-only payload and WhatsApp timeout', () async {
    await remote.requestOtp('01000000000');
    expect(adapter.requests.single.path, '/auth/otp/request');
    expect(adapter.requests.single.data, {
      'phoneNumber': '01000000000',
      'clientType': 'mobile',
    });
    expect(
      adapter.requests.single.headers['X-Device-Id'],
      '123e4567-e89b-42d3-a456-426614174000',
    );
    expect(
      adapter.requests.single.receiveTimeout,
      const Duration(seconds: 130),
    );
    expect(dio.options.receiveTimeout, const Duration(seconds: 15));
  });
  test('request forwards the stored install ID for the resend cooldown', () async {
    when(() => storage.getDeviceId()).thenAnswer(
      (_) async => 'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee',
    );
    await remote.requestOtp('01100000000');
    expect(
      adapter.requests.single.headers['X-Device-Id'],
      'aaaaaaaa-bbbb-4ccc-8ddd-eeeeeeeeeeee',
    );
    expect(adapter.requests.single.data['phoneNumber'], '01100000000');
  });
  test(
    'verify decodes HOME including nullable address and optional cached FCM',
    () async {
      when(() => fcm.cachedToken).thenReturn('fcm');
      adapter.body = {
        'success': true,
        'data': session(address: 'Saved address'),
      };
      final result =
          await remote.verifyOtp('01000000000', '123456') as OtpSession;
      expect(result.user.address, 'Saved address');
      expect(result.user.token, 'access');
      expect(adapter.requests.single.path, '/auth/otp/verify');
      expect(adapter.requests.single.data, {
        'phoneNumber': '01000000000',
        'otp': '123456',
        'clientType': 'mobile',
        'fcmToken': 'fcm',
      });
      adapter.body = {'success': true, 'data': session()};
      expect(
        ((await remote.verifyOtp('01000000000', '123456')) as OtpSession)
            .user
            .address,
        isNull,
      );
    },
  );
  test('unknown phone only returns registration credential', () async {
    adapter.body = {
      'success': true,
      'data': {
        'nextStep': 'COMPLETE_PROFILE',
        'registrationToken': 'short-lived',
      },
    };
    final result =
        await remote.verifyOtp('01000000000', '123456') as OtpCompleteProfile;
    expect(result.registrationToken, 'short-lived');
    expect(
      (adapter.requests.single.data as Map).containsKey('fcmToken'),
      isFalse,
    );
  });
  test(
    'completion sends trimmed profile, no role or phone, and decodes session',
    () async {
      adapter.body = {'success': true, 'data': session(address: 'Address')};
      final result = await remote.completeRegistration(
        'credential',
        ' Name ',
        ' Address ',
      );
      expect(result.toEntity().address, 'Address');
      expect(adapter.requests.single.path, '/auth/register/complete');
      expect(adapter.requests.single.data, {
        'registrationToken': 'credential',
        'fullName': 'Name',
        'address': 'Address',
      });
    },
  );
  test(
    'repository preserves error code, Arabic message and Retry-After',
    () async {
      adapter.status = 429;
      adapter.body = {
        'success': false,
        'error': 'OTP_COOLDOWN',
        'message': 'انتظر قبل إعادة الإرسال',
      };
      final result =
          await AuthRepositoryImpl(remote).requestOtp('01000000000')
              as Failure<void>;
      expect(result.retryAfterSeconds, 120);
      expect(result.code, 'OTP_COOLDOWN');
      expect(result.message, 'انتظر قبل إعادة الإرسال');
    },
  );
  test('repository retains expired registration code', () async {
    adapter.status = 401;
    adapter.body = {'success': false, 'error': 'REGISTRATION_TOKEN_EXPIRED'};
    final result = await AuthRepositoryImpl(
      remote,
    ).completeRegistration('expired', 'Name', 'Address');
    expect(
      result,
      isA<Failure>().having(
        (e) => e.code,
        'code',
        'REGISTRATION_TOKEN_EXPIRED',
      ),
    );
  });

  for (final entry in {
    'OTP_EXPIRED': 'انتهت صلاحية رمز التحقق، أعد إرسال رمز جديد',
    'OTP_ALREADY_USED': 'تم استخدام رمز التحقق بالفعل، أعد إرسال رمز جديد',
    'OTP_ATTEMPTS_EXCEEDED':
        'تجاوزت عدد محاولات التحقق، أعد إرسال رمز جديد بعد انتهاء المهلة',
    'ACCOUNT_DISABLED': 'الحساب موقوف، تواصل مع الدعم',
  }.entries) {
    test(
      'English ${entry.key} gets Arabic recovery without losing metadata',
      () async {
        adapter.status = entry.key == 'ACCOUNT_DISABLED' ? 403 : 400;
        adapter.body = {
          'success': false,
          'error': entry.key,
          'message': 'English backend error',
        };
        final result =
            await AuthRepositoryImpl(remote).verifyOtp('01000000000', '123456')
                as Failure<OtpResult>;
        expect(result.message, entry.value);
        expect(result.code, entry.key);
        expect(result.retryAfterSeconds, 120);
      },
    );
  }

  test('unknown server errors do not suggest a connection failure', () async {
    adapter.status = 500;
    adapter.body = {
      'success': false,
      'error': 'SERVER_ERROR',
      'message': 'Internal server error',
    };
    final result =
        await AuthRepositoryImpl(remote).requestOtp('01000000000')
            as Failure<void>;
    expect(result.message, 'تعذر إتمام الطلب، حاول مرة أخرى');
    expect(result.code, 'SERVER_ERROR');
  });

  test(
    'registration account restriction keeps its code instead of expiring the credential',
    () async {
      adapter.status = 403;
      adapter.body = {
        'success': false,
        'error': 'ACCOUNT_DISABLED',
        'message': 'Account disabled',
      };
      final result = await AuthRepositoryImpl(
        remote,
      ).completeRegistration('token', 'Name', 'Address');
      expect(
        result,
        isA<Failure>().having((e) => e.code, 'code', 'ACCOUNT_DISABLED'),
      );
    },
  );
}
