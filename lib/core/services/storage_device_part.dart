part of 'storage_service.dart';

/// Device-scoped metadata (persistent device ID, OTP cooldown deadline,
/// What's New release tracking, cached customer support phone) preserved across
/// user sessions.
mixin _StorageDeviceMixin on ChangeNotifier {
  SharedPreferences get _prefs;

  static const String _customerServicePhoneKey = 'customer_service_phone';
  static const String _deviceIdKey = 'device_install_id';
  static const String _iosKeychainDeviceIdKey =
      'tawseel_persistent_device_id_v1';
  static const String _otpGlobalRetryAtKey = 'otp_global_retry_at_ms';
  static const String _whatsNewSeenKey = 'whats_new_seen_release_id';
  static const MethodChannel _deviceIdChannel = MethodChannel(
    'com.express.biala/device_id',
  );
  static const FlutterSecureStorage _iosKeychain = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
  );
  static final _deviceIdPattern = RegExp(
    r'^(?:[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}|hw-[0-9a-f]{32,60})$',
  );
  String? _cachedDeviceId;

  /// Caches the support phone number so it can be shown offline-first on the
  /// next app open, before the network refresh completes.
  Future<void> saveCustomerServicePhone(String phone) async {
    await _prefs.setString(_customerServicePhoneKey, phone);
  }

  String? getCustomerServicePhone() =>
      _prefs.getString(_customerServicePhoneKey);

  /// Last "What's New" release identifier shown on this install (preserved
  /// across logout so re-signing in never re-prompts for the same release).
  String? getSeenWhatsNewReleaseId() => _prefs.getString(_whatsNewSeenKey);

  Future<void> markWhatsNewSeen(String releaseId) async {
    await _prefs.setString(_whatsNewSeenKey, releaseId);
  }

  /// Persisted global OTP cooldown deadline (preserved across restarts,
  /// logout, and [StorageService.clearSession] so closing the app does not
  /// hide the wait).
  DateTime? getOtpRetryAt() {
    final ms = _prefs.getInt(_otpGlobalRetryAtKey);
    if (ms == null || ms <= 0) return null;
    return DateTime.fromMillisecondsSinceEpoch(ms);
  }

  Future<void> saveOtpRetryAt(DateTime deadline) async {
    await _prefs.setInt(_otpGlobalRetryAtKey, deadline.millisecondsSinceEpoch);
  }

  /// Persistent device ID for the server-side OTP resend cooldown:
  /// - Android: SHA-256 of `Settings.Secure.ANDROID_ID` (`hw-<40 hex>`),
  ///   which survives Clear Data and Uninstall/Reinstall for the same signing key.
  /// - iOS: stored in iOS Keychain (`hw-<40 hex>`), which survives Uninstall/Reinstall.
  /// - Fallback (tests / non-mobile / unavailable native channel): UUID v4 in SharedPreferences.
  Future<String> getDeviceId() async {
    final cached = _cachedDeviceId;
    if (cached != null && _deviceIdPattern.hasMatch(cached)) return cached;

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      final nativeId = await _readAndroidPersistentDeviceId();
      if (nativeId != null) {
        _cachedDeviceId = nativeId;
        await _prefs.setString(_deviceIdKey, nativeId);
        return nativeId;
      }
    }

    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.iOS) {
      final keychainId = await _readOrCreateIosKeychainDeviceId();
      if (keychainId != null) {
        _cachedDeviceId = keychainId;
        await _prefs.setString(_deviceIdKey, keychainId);
        return keychainId;
      }
    }

    final stored = _prefs.getString(_deviceIdKey);
    if (stored != null && _deviceIdPattern.hasMatch(stored)) {
      _cachedDeviceId = stored;
      return stored;
    }
    final id = _newUuidV4();
    _cachedDeviceId = id;
    await _prefs.setString(_deviceIdKey, id);
    return id;
  }

  static Future<String?> _readAndroidPersistentDeviceId() async {
    try {
      final raw = await _deviceIdChannel.invokeMethod<String>(
        'getPersistentDeviceId',
      );
      if (raw != null && _deviceIdPattern.hasMatch(raw)) {
        return raw.toLowerCase();
      }
    } catch (_) {
      // MissingPluginException in tests or broken ROM: fall back safely.
    }
    return null;
  }

  static Future<String?> _readOrCreateIosKeychainDeviceId() async {
    try {
      final existing = await _iosKeychain.read(key: _iosKeychainDeviceIdKey);
      if (existing != null && _deviceIdPattern.hasMatch(existing)) {
        return existing.toLowerCase();
      }
      final created = _newHardwareStyleId();
      await _iosKeychain.write(key: _iosKeychainDeviceIdKey, value: created);
      return created;
    } catch (_) {
      // Keychain unavailable in test environment: fall back safely.
      return null;
    }
  }

  static String _newHardwareStyleId() {
    final random = Random.secure();
    final bytes = List<int>.generate(20, (_) => random.nextInt(256));
    final hex = bytes.map((b) => b.toRadixString(16).padLeft(2, '0')).join();
    return 'hw-$hex';
  }

  /// RFC 4122 version-4 UUID from a cryptographically secure RNG, without a
  /// new package dependency.
  static String _newUuidV4() {
    final random = Random.secure();
    final bytes = List<int>.generate(16, (_) => random.nextInt(256));
    bytes[6] = (bytes[6] & 0x0f) | 0x40;
    bytes[8] = (bytes[8] & 0x3f) | 0x80;
    final hex = bytes
        .map((b) => b.toRadixString(16).padLeft(2, '0'))
        .join();
    return '${hex.substring(0, 8)}-${hex.substring(8, 12)}-'
        '${hex.substring(12, 16)}-${hex.substring(16, 20)}-'
        '${hex.substring(20, 32)}';
  }
}
