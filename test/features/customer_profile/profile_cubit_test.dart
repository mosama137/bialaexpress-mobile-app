import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mocktail/mocktail.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/network/api_client.dart';
import 'package:tawseel/core/services/storage_service.dart';
import 'package:tawseel/core/services/user_profile_service.dart';
import 'package:tawseel/features/auth/domain/usecases/delete_account_usecase.dart';
import 'package:tawseel/features/customer_profile/presentation/cubit/profile_cubit.dart';
import 'package:tawseel/features/customer_profile/presentation/cubit/profile_state.dart';
import 'package:tawseel/features/driver_profile/presentation/cubit/driver_profile_cubit.dart';
import 'package:tawseel/features/driver_home/domain/usecases/update_status_usecase.dart';

class MockApi extends Mock implements ApiClient {}

class MockDio extends Mock implements Dio {}

class MockDelete extends Mock implements DeleteAccountUseCase {}

class MockStatus extends Mock implements UpdateStatusUseCase {}

void main() {
  late StorageService storage;
  late MockApi api;
  late MockDio dio;
  late UserProfileService service;
  late ProfileCubit customer;
  late DriverProfileCubit captain;
  Response<dynamic> response(Map<String, dynamic> data) => Response(
    requestOptions: RequestOptions(path: '/auth/user'),
    data: {'success': true, 'data': data},
  );
  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    storage = StorageService(await SharedPreferences.getInstance());
    await storage.saveUserProfile(
      userId: 1,
      fullName: 'Name',
      phoneNumber: '01000000000',
      address: 'Saved address',
    );
    await storage.setUserRole('customer');
    dio = MockDio();
    api = MockApi();
    when(() => api.dio).thenReturn(dio);
    when(() => dio.get('/auth/user')).thenThrow(Exception('offline'));
    service = UserProfileService(api, storage);
    customer = ProfileCubit(storage, api, MockDelete(), service);
    captain = DriverProfileCubit(
      storage,
      api,
      MockStatus(),
      MockDelete(),
      service,
    );
  });
  tearDown(() async {
    await customer.close();
    await captain.close();
  });

  for (final isCaptain in [false, true]) {
    test(
      '${isCaptain ? 'captain' : 'customer'} accepts a trimmed 50-character address',
      () async {
        final address = 'ع' * 50;
        when(
          () => dio.post('/auth/user', data: {'address': address}),
        ).thenAnswer((_) async => response({'address': address}));
        if (isCaptain) {
          await captain.loadProfile();
          await captain.updateAddress(' $address ');
        } else {
          await customer.loadProfile();
          await customer.updateAddress(' $address ');
        }
        final state =
            (isCaptain ? captain.state : customer.state) as ProfileLoaded;
        expect(state.profile.address, address);
        expect(storage.getAddress(), address);
        verify(
          () => dio.post('/auth/user', data: {'address': address}),
        ).called(1);
      },
    );
    for (final address in ['ع' * 51, '   ']) {
      test(
        '${isCaptain ? 'captain' : 'customer'} rejects invalid address of length ${address.length} without a request',
        () async {
          if (isCaptain) {
            await captain.loadProfile();
            await captain.updateAddress(address);
          } else {
            await customer.loadProfile();
            await customer.updateAddress(address);
          }
          final state =
              (isCaptain ? captain.state : customer.state)
                  as ProfileNameUpdateError;
          expect(state.message, 'أدخل العنوان (حتى 50 حرفاً)');
          expect(state.profile.address, 'Saved address');
          expect(storage.getAddress(), 'Saved address');
          verifyNever(() => dio.post('/auth/user', data: any(named: 'data')));
        },
      );
    }
    test(
      '${isCaptain ? 'captain' : 'customer'} preserves legacy address on load, rejected save, and subsequent name-only edit',
      () async {
        final legacyAddress = 'ع' * 80;
        await storage.saveUserProfile(
          userId: 1,
          fullName: 'Name',
          phoneNumber: '01000000000',
          address: legacyAddress,
        );
        if (isCaptain) {
          await captain.loadProfile();
        } else {
          await customer.loadProfile();
        }
        final loaded =
            (isCaptain ? captain.state : customer.state) as ProfileLoaded;
        expect(loaded.profile.address, legacyAddress);
        if (isCaptain) {
          await captain.updateAddress(legacyAddress);
        } else {
          await customer.updateAddress(legacyAddress);
        }
        final rejected =
            (isCaptain ? captain.state : customer.state)
                as ProfileNameUpdateError;
        expect(rejected.profile.address, legacyAddress);
        expect(storage.getAddress(), legacyAddress);
        verifyNever(() => dio.post('/auth/user', data: any(named: 'data')));

        when(
          () => dio.post('/auth/user', data: {'fullName': 'New name'}),
        ).thenAnswer((_) async => response({'fullName': 'New name'}));
        if (isCaptain) {
          await captain.updateName('New name');
        } else {
          await customer.updateName('New name');
        }
        final updated =
            (isCaptain ? captain.state : customer.state) as ProfileLoaded;
        expect(updated.profile.name, 'New name');
        expect(updated.profile.address, legacyAddress);
        expect(storage.getAddress(), legacyAddress);
        verify(
          () => dio.post('/auth/user', data: {'fullName': 'New name'}),
        ).called(1);
      },
    );
    test(
      '${isCaptain ? 'captain' : 'customer'} name-only update preserves address and phone',
      () async {
        when(
          () => dio.post('/auth/user', data: {'fullName': 'New name'}),
        ).thenAnswer((_) async => response({'fullName': 'New name'}));
        if (isCaptain) {
          await captain.loadProfile();
          await captain.updateName(' New name ');
        } else {
          await customer.loadProfile();
          await customer.updateName(' New name ');
        }
        final state =
            (isCaptain ? captain.state : customer.state) as ProfileLoaded;
        expect(state.profile.name, 'New name');
        expect(state.profile.address, 'Saved address');
        expect(state.profile.phone, '01000000000');
        expect(storage.getAddress(), 'Saved address');
      },
    );
    test(
      '${isCaptain ? 'captain' : 'customer'} address-only update preserves identity',
      () async {
        when(
          () => dio.post('/auth/user', data: {'address': 'New address'}),
        ).thenAnswer((_) async => response({'address': 'New address'}));
        if (isCaptain) {
          await captain.loadProfile();
          await captain.updateAddress(' New address ');
        } else {
          await customer.loadProfile();
          await customer.updateAddress(' New address ');
        }
        final state =
            (isCaptain ? captain.state : customer.state) as ProfileLoaded;
        expect(state.profile.name, 'Name');
        expect(state.profile.address, 'New address');
        expect(state.profile.phone, '01000000000');
      },
    );
    test(
      '${isCaptain ? 'captain' : 'customer'} offline load retains cached identity and failed update retains profile',
      () async {
        when(() => dio.post('/auth/user', data: any(named: 'data'))).thenThrow(
          DioException(requestOptions: RequestOptions(path: '/auth/user')),
        );
        if (isCaptain) {
          await captain.loadProfile();
          await captain.updateAddress('New address');
        } else {
          await customer.loadProfile();
          await customer.updateAddress('New address');
        }
        final state =
            (isCaptain ? captain.state : customer.state)
                as ProfileNameUpdateError;
        expect(state.profile.address, 'Saved address');
        expect(storage.getAddress(), 'Saved address');
      },
    );
  }

  test('cached session fetches current address using GET /auth/user', () async {
    await storage.saveUserProfile(
      userId: 1,
      fullName: 'Name',
      phoneNumber: '01000000000',
    );
    when(() => dio.get('/auth/user')).thenAnswer(
      (_) async => response({
        'userId': 1,
        'fullName': 'Real name',
        'phoneNumber': '01000000000',
        'address': 'Current address',
      }),
    );
    await customer.loadProfile();
    expect(
      (customer.state as ProfileLoaded).profile.address,
      'Current address',
    );
    expect(storage.getFullName(), 'Real name');
  });

  test(
    'late refresh after logout/account switch cannot overwrite next identity',
    () async {
      final pending = Completer<Response<dynamic>>();
      when(() => dio.get('/auth/user')).thenAnswer((_) => pending.future);
      final refresh = service.refresh();
      await storage.clearSession();
      await storage.saveUserProfile(
        userId: 2,
        fullName: 'Other',
        phoneNumber: '01100000000',
        address: 'Other address',
      );
      pending.complete(
        response({'userId': 1, 'fullName': 'Old', 'address': 'Old address'}),
      );
      expect(await refresh, isFalse);
      expect(storage.getFullName(), 'Other');
      expect(storage.getAddress(), 'Other address');
    },
  );

  test('name update wins over older in-flight profile refresh', () async {
    final pending = Completer<Response<dynamic>>();
    when(() => dio.get('/auth/user')).thenAnswer((_) => pending.future);
    final refresh = service.refresh();
    await Future<void>.delayed(Duration.zero);
    when(
      () => dio.post('/auth/user', data: any(named: 'data')),
    ).thenAnswer((_) async => response({'fullName': 'New'}));
    await service.update(fullName: 'New');
    pending.complete(
      response({'userId': 1, 'fullName': 'Old', 'address': 'Old address'}),
    );
    expect(await refresh, isFalse);
    expect(storage.getFullName(), 'New');
    expect(storage.getAddress(), 'Saved address');
  });

  for (final getFails in [false, true]) {
    test(
      'pending address POST survives a later refresh (GET fails: $getFails)',
      () async {
        await customer.loadProfile();
        final post = Completer<Response<dynamic>>();
        final get = Completer<Response<dynamic>>();
        when(
          () => dio.post('/auth/user', data: {'address': 'New address'}),
        ).thenAnswer((_) => post.future);
        when(() => dio.get('/auth/user')).thenAnswer((_) => get.future);
        clearInteractions(dio);
        final update = customer.updateAddress('New address');
        await Future<void>.delayed(Duration.zero);
        verify(
          () => dio.post('/auth/user', data: {'address': 'New address'}),
        ).called(1);
        final refresh = service.refresh();
        await Future<void>.delayed(Duration.zero);
        verifyNever(() => dio.get('/auth/user'));
        post.complete(response({'address': 'New address'}));
        await update;
        expect(storage.getAddress(), 'New address');
        expect(
          (customer.state as ProfileLoaded).profile.address,
          'New address',
        );
        await Future<void>.delayed(Duration.zero);
        verify(() => dio.get('/auth/user')).called(1);
        if (getFails) {
          get.completeError(Exception('GET failed'));
        } else {
          get.complete(response({'userId': 1, 'address': 'New address'}));
        }
        expect(await refresh, !getFails);
        expect(storage.getAddress(), 'New address');
        expect(storage.getFullName(), 'Name');
      },
    );
  }

  test('writes are serialized and preserve omitted fields', () async {
    final firstPost = Completer<Response<dynamic>>();
    when(
      () => dio.post('/auth/user', data: {'address': 'New address'}),
    ).thenAnswer((_) => firstPost.future);
    when(
      () => dio.post('/auth/user', data: {'fullName': 'New name'}),
    ).thenAnswer((_) async => response({'fullName': 'New name'}));
    final address = service.update(address: 'New address');
    final name = service.update(fullName: 'New name');
    await Future<void>.delayed(Duration.zero);
    verifyNever(() => dio.post('/auth/user', data: {'fullName': 'New name'}));
    firstPost.complete(response({'address': 'New address'}));
    expect(await address, isTrue);
    expect(await name, isTrue);
    expect(storage.getAddress(), 'New address');
    expect(storage.getFullName(), 'New name');
  });

  test('failed write releases queued writes and refreshes', () async {
    final firstPost = Completer<Response<dynamic>>();
    when(
      () => dio.post('/auth/user', data: {'address': 'Failed address'}),
    ).thenAnswer((_) => firstPost.future);
    when(
      () => dio.post('/auth/user', data: {'address': 'Saved address'}),
    ).thenAnswer((_) async => response({'address': 'Saved address'}));
    when(
      () => dio.get('/auth/user'),
    ).thenAnswer((_) async => response({'address': 'Saved address'}));
    final failedWrite = service.update(address: 'Failed address');
    final failure = expectLater(failedWrite, throwsException);
    final nextWrite = service.update(address: 'Saved address');
    final refresh = service.refresh();
    await Future<void>.delayed(Duration.zero);
    firstPost.completeError(Exception('POST failed'));
    await failure;
    expect(await nextWrite, isTrue);
    expect(await refresh, isTrue);
    expect(storage.getAddress(), 'Saved address');
  });

  test(
    'session clear removes all personal recipient drafts and address but keeps onboarding',
    () async {
      await storage.setOnboardingCompleted(true);
      await storage.saveCartRecipientInfo(
        name: 'Recipient',
        phone: '01000000000',
        address: 'Private',
        notes: 'Private note',
      );
      await storage.clearSession();
      expect(storage.getAddress(), isNull);
      expect(storage.getFullName(), isNull);
      expect(storage.getPhoneNumber(), isNull);
      expect(storage.getCartRecipientName(), isNull);
      expect(storage.getCartRecipientPhone(), isNull);
      expect(storage.getCartRecipientAddress(), isNull);
      expect(storage.getCartRecipientNotes(), isNull);
      expect(storage.isOnboardingCompleted(), isTrue);
    },
  );

  test(
    'account switch clears old drafts and persists nullable address',
    () async {
      await storage.saveCartRecipientInfo(
        name: 'Recipient',
        phone: '01000000000',
        address: 'Private',
        notes: 'Note',
      );
      await storage.saveUserProfile(
        userId: 2,
        fullName: 'Other',
        phoneNumber: '01100000000',
      );
      expect(storage.getAddress(), isNull);
      expect(storage.getCartRecipientAddress(), isNull);
      final reloaded = StorageService(await SharedPreferences.getInstance());
      expect(reloaded.getFullName(), 'Other');
      expect(reloaded.getPhoneNumber(), '01100000000');
    },
  );
}
