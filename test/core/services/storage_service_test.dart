import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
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
  TestWidgetsFlutterBinding.ensureInitialized();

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

  test(
    'Android native persistent device ID survives empty SharedPreferences (Clear Data / Reinstall)',
    () async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      const channel = MethodChannel('com.express.biala/device_id');
      final hardwareId = 'hw-${'a1b2c3d4' * 5}';
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(channel, (call) async {
            if (call.method == 'getPersistentDeviceId') return hardwareId;
            return null;
          });
      addTearDown(() {
        debugDefaultTargetPlatformOverride = null;
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      final beforeWipe = await _storage({});
      expect(await beforeWipe.getDeviceId(), hardwareId);

      // Simulate Clear Data / Uninstall + Reinstall (empty SharedPreferences).
      final afterWipe = await _storage({});
      expect(await afterWipe.getDeviceId(), hardwareId);
    },
  );

  test('persisted OTP cooldown deadline survives clearSession', () async {
    final storage = await _storage({});
    final deadline = DateTime.utc(2026, 12, 4, 12, 30);
    await storage.saveOtpRetryAt(deadline);
    await storage.clearSession();
    expect(storage.getOtpRetryAt()?.toUtc(), deadline);
  });
}
