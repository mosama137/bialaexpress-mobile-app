import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:tawseel/core/services/storage_service.dart';

final _uuidV4 = RegExp(
  r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
);

Future<StorageService> _storage(Map<String, Object> values) async {
  SharedPreferences.setMockInitialValues(values);
  return StorageService(await SharedPreferences.getInstance());
}

void main() {
  test('device ID is a stable UUID v4 across calls and restarts', () async {
    final first = await _storage({});
    final id = await first.getDeviceId();
    expect(_uuidV4.hasMatch(id), isTrue);
    expect(await first.getDeviceId(), id);

    final second = await _storage({'device_install_id': id});
    expect(await second.getDeviceId(), id);
  });

  test('invalid stored device ID is replaced with a fresh UUID', () async {
    final storage = await _storage({'device_install_id': 'not-a-uuid'});
    final id = await storage.getDeviceId();
    expect(_uuidV4.hasMatch(id), isTrue);
    expect(id, isNot('not-a-uuid'));
  });

  test('device ID survives session clear and logout', () async {
    final storage = await _storage({});
    final id = await storage.getDeviceId();
    await storage.saveUserProfile(
      userId: 1,
      fullName: 'Name',
      phoneNumber: '01000000000',
    );
    await storage.clearSession();
    expect(await storage.getDeviceId(), id);
  });
}
