import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/store_summary.dart';

@lazySingleton
class StorageService extends ChangeNotifier {
  final SharedPreferences _prefs;

  StorageService(this._prefs);

  static const String _onboardingCompletedKey = 'is_onboarding_completed';
  static const String _userRoleKey = 'user_role';
  static const String _userIdKey = 'user_id';
  static const String _fullNameKey = 'user_full_name';
  static const String _phoneNumberKey = 'user_phone_number';
  static const String _addressKey = 'user_address';
  static const String _serviceAreaIdKey = 'user_service_area_id';
  static const String _serviceAreaNameKey = 'user_service_area_name';
  static const String _suggestedAreaNameKey = 'user_suggested_area_name';
  static const String _availableRolesKey = 'user_available_roles';
  static const String _primaryRoleKey = 'user_primary_role';
  static const String _storeSummaryKey = 'user_store_summary';
  bool _profileSyncedThisSession = false;
  bool get profileSyncedThisSession => _profileSyncedThisSession;
  int _sessionGeneration = 0;
  // Invalidates native work immediately, before asynchronous profile writes
  // finish and the role is ready to trigger checks for the next session.
  final sessionInvalidation = ChangeNotifier();
  int get sessionGeneration => _sessionGeneration;
  bool _isLoggingOut = false;
  bool get isLoggingOut => _isLoggingOut;

  static const String _cartKey = 'shop_cart';
  static const String _cartRecipientNameKey = 'shop_cart_recipient_name';
  static const String _cartRecipientPhoneKey = 'shop_cart_recipient_phone';
  static const String _cartRecipientAddressKey = 'shop_cart_recipient_address';
  static const String _cartRecipientNotesKey = 'shop_cart_recipient_notes';
  static const String _cartRecipientFallbackKey =
      'shop_cart_recipient_fallback_v2';
  static const String _productCatalogPrefix = 'product_catalog_v1_';
  static const String _productCatalogLruKey = 'product_catalog_lru_v1';
  static const int maxCachedCatalogs = 15;
  static const String _homeOffersCacheKey = 'home_offers_cache_v1';
  static const String _shopStoresCacheKey = 'shop_stores_cache_v1';
  static const String _clientPricingCacheKey = 'client_pricing_cache_v1';
  static const String _shippingRecipientsPrefix = 'shipping_recipients_v1_';
  static const int _shippingRecipientsLimit = 8;
  static const String _prescriptionDraftPrefix = 'prescription_draft_v1_';
  static const Duration _prescriptionDraftTtl = Duration(hours: 24);
  static const String _customerServicePhoneKey = 'customer_service_phone';
  static const String _deviceIdKey = 'device_install_id';
  static const String _iosKeychainDeviceIdKey = 'tawseel_persistent_device_id_v1';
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

  bool isCurrentSession(int generation) =>
      !_isLoggingOut && generation == _sessionGeneration;

  void beginLogout() {
    if (_isLoggingOut) return;
    _isLoggingOut = true;
    _sessionGeneration++;
    sessionInvalidation.notifyListeners();
    notifyListeners();
  }

  void endLogout() => _isLoggingOut = false;

  /// Invalidates in-flight role-scoped requests when switching active session roles.
  void bumpSessionGeneration() {
    _sessionGeneration++;
    sessionInvalidation.notifyListeners();
  }

  /// Check if the user has completed the onboarding flow.
  bool isOnboardingCompleted() {
    return _prefs.getBool(_onboardingCompletedKey) ?? false;
  }

  /// Set the onboarding completion state.
  Future<bool> setOnboardingCompleted(bool completed) async {
    return await _prefs.setBool(_onboardingCompletedKey, completed);
  }

  /// Get the stored user role ('customer' or 'driver') if logged in.
  String? getUserRole() {
    return _prefs.getString(_userRoleKey);
  }

  /// Set the logged-in user role. Null values clear the session.
  Future<bool> setUserRole(String? role) async {
    if (role != null && _isLoggingOut) return false;
    final saved = role == null
        ? await _prefs.remove(_userRoleKey)
        : await _prefs.setString(_userRoleKey, role);
    notifyListeners();
    return saved;
  }

  static const String _ordersHistoryDetailKey = 'orders_history_detail';
  static const String _offlineCachePrefix = 'offline_cache_';

  Future<void> _clearUserScopedCaches() async {
    final offlineCacheKeys = _prefs
        .getKeys()
        .where(
          (key) =>
              key.startsWith(_offlineCachePrefix) ||
              key.startsWith('captain_collected_shops_'),
        )
        .toList();
    await Future.wait([
      _prefs.remove(_cartKey),
      _prefs.remove(_ordersHistoryDetailKey),
      _prefs.remove(_clientPricingCacheKey),
      ...offlineCacheKeys.map(_prefs.remove),
    ]);
  }

  /// Persist the logged-in user's profile fields for use after app restart.
  Future<void> saveUserProfile({
    required int userId,
    required String fullName,
    required String phoneNumber,
    String? address,
    String? serviceAreaId,
    bool updateServiceArea = false,
    String? serviceAreaName,
    String? suggestedAreaName,
    bool markSynced = false,
  }) async {
    if (_isLoggingOut) return;
    if (getUserId() != userId) {
      _sessionGeneration++;
      _profileSyncedThisSession = false;
      sessionInvalidation.notifyListeners();
      final generation = _sessionGeneration;
      await Future.wait([
        clearCartRecipientInfo(),
        _clearUserScopedCaches(),
      ]);
      if (!isCurrentSession(generation)) return;
    }
    final generation = _sessionGeneration;
    final writes = <Future<bool>>[
      _prefs.setInt(_userIdKey, userId),
      _prefs.setString(_fullNameKey, fullName),
      _prefs.setString(_phoneNumberKey, phoneNumber),
      if (address == null)
        _prefs.remove(_addressKey)
      else
        _prefs.setString(_addressKey, address),
    ];
    if (updateServiceArea) {
      final previousAreaId = getServiceAreaId();
      final nextAreaId = (serviceAreaId == null || serviceAreaId.isEmpty)
          ? null
          : serviceAreaId;
      if (previousAreaId != nextAreaId) {
        writes.add(_prefs.remove(_clientPricingCacheKey));
      }
      if (serviceAreaId == null || serviceAreaId.isEmpty) {
        writes.addAll([
          _prefs.remove(_serviceAreaIdKey),
          _prefs.remove(_serviceAreaNameKey),
          _prefs.remove(_suggestedAreaNameKey),
        ]);
      } else {
        writes.add(_prefs.setString(_serviceAreaIdKey, serviceAreaId));
        writes.add(
          serviceAreaName == null || serviceAreaName.isEmpty
              ? _prefs.remove(_serviceAreaNameKey)
              : _prefs.setString(_serviceAreaNameKey, serviceAreaName),
        );
        writes.add(
          suggestedAreaName == null || suggestedAreaName.isEmpty
              ? _prefs.remove(_suggestedAreaNameKey)
              : _prefs.setString(_suggestedAreaNameKey, suggestedAreaName),
        );
      }
    }
    await Future.wait(writes);
    if (!isCurrentSession(generation)) return;
    if (markSynced) _profileSyncedThisSession = true;
    notifyListeners();
  }

  int? getUserId() => _prefs.getInt(_userIdKey);
  String? getFullName() => _prefs.getString(_fullNameKey);
  String? getPhoneNumber() => _prefs.getString(_phoneNumberKey);
  String? getAddress() => _prefs.getString(_addressKey);
  String? getServiceAreaId() => _prefs.getString(_serviceAreaIdKey);
  String? getServiceAreaName() => _prefs.getString(_serviceAreaNameKey);
  String? getSuggestedAreaName() => _prefs.getString(_suggestedAreaNameKey);
  bool get isOtherServiceArea => getServiceAreaId() == 'OTHER';

  /// Available backend roles for this account (e.g. ['STORE', 'USER'], ['CAPTAIN', 'USER'], ['USER']).
  List<String> getAvailableRoles() {
    final stored = _prefs.getStringList(_availableRolesKey);
    if (stored != null && stored.isNotEmpty) return List<String>.unmodifiable(stored);
    final role = getUserRole();
    if (role == 'driver') return const ['CAPTAIN', 'USER'];
    if (role == 'store') return const ['STORE', 'USER'];
    return const ['USER'];
  }

  bool get canSwitchRole => getAvailableRoles().length > 1;

  String? getPrimaryRole() => _prefs.getString(_primaryRoleKey);

  StoreSummary? getStoreSummary() {
    final raw = _prefs.getString(_storeSummaryKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return StoreSummary.fromJson(decoded);
      }
    } catch (_) {}
    return null;
  }

  Future<void> saveRoleMetadata({
    List<String>? availableRoles,
    String? primaryRole,
    StoreSummary? store,
    bool updateStore = false,
  }) async {
    if (_isLoggingOut) return;
    final writes = <Future<bool>>[];
    if (availableRoles != null && availableRoles.isNotEmpty) {
      writes.add(_prefs.setStringList(_availableRolesKey, availableRoles));
    }
    if (primaryRole != null && primaryRole.isNotEmpty) {
      writes.add(_prefs.setString(_primaryRoleKey, primaryRole));
    }
    if (updateStore) {
      if (store == null) {
        writes.add(_prefs.remove(_storeSummaryKey));
      } else {
        writes.add(_prefs.setString(_storeSummaryKey, jsonEncode(store.toJson())));
      }
    }
    if (writes.isNotEmpty) {
      await Future.wait(writes);
      notifyListeners();
    }
  }

  /// Recent shipping recipients for the store quick-add flow. Scoped to the
  /// signed-in account so switching users never leaks recipients.
  String get _shippingRecipientsKey =>
      '$_shippingRecipientsPrefix${getUserId() ?? 'guest'}';

  List<Map<String, String>> getShippingRecipients() {
    final raw = _prefs.getString(_shippingRecipientsKey);
    if (raw == null || raw.isEmpty) return const [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! List) return const [];
      return decoded
          .whereType<Map>()
          .map(
            (entry) => {
              'name': '${entry['name'] ?? ''}',
              'phone': '${entry['phone'] ?? ''}',
              'address': '${entry['address'] ?? ''}',
            },
          )
          .where((entry) => entry['phone']!.isNotEmpty)
          .toList();
    } catch (_) {
      return const [];
    }
  }

  Future<void> saveShippingRecipient({
    required String name,
    required String phone,
    required String address,
  }) async {
    final trimmedPhone = phone.trim();
    final trimmedName = name.trim();
    if (trimmedPhone.isEmpty || trimmedName.isEmpty) return;
    final entry = {
      'name': trimmedName,
      'phone': trimmedPhone,
      'address': address.trim(),
    };
    final recipients = getShippingRecipients()
      ..removeWhere((item) => item['phone'] == trimmedPhone);
    recipients.insert(0, entry);
    if (recipients.length > _shippingRecipientsLimit) {
      recipients.removeRange(_shippingRecipientsLimit, recipients.length);
    }
    await _prefs.setString(_shippingRecipientsKey, jsonEncode(recipients));
  }

  /// Persists the shop cart as a raw JSON string (encoding is the caller's job).
  Future<void> saveCartJson(String json) async {
    await _prefs.setString(_cartKey, json);
  }

  String? getCartJson() => _prefs.getString(_cartKey);

  Future<void> clearCart() async {
    await _prefs.remove(_cartKey);
  }

  String get _prescriptionDraftKey =>
      '$_prescriptionDraftPrefix${getUserId() ?? 'guest'}';

  /// Persists a recently uploaded temporary prescription URL so it survives
  /// app restarts even before being attached to a pharmacy place in the cart.
  Future<void> savePrescriptionDraft(String imgUrl) async {
    final trimmed = imgUrl.trim();
    if (trimmed.isEmpty) {
      await clearPrescriptionDraft();
      return;
    }
    await _prefs.setString(
      _prescriptionDraftKey,
      jsonEncode({
        'imgUrl': trimmed,
        'savedAtMs': DateTime.now().millisecondsSinceEpoch,
      }),
    );
  }

  String? getPrescriptionDraftUrl() {
    final raw = _prefs.getString(_prescriptionDraftKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      if (decoded is! Map<String, dynamic>) {
        unawaited(clearPrescriptionDraft());
        return null;
      }
      final url = decoded['imgUrl']?.toString().trim();
      final savedAtMs = decoded['savedAtMs'];
      if (url == null || url.isEmpty || savedAtMs is! int) {
        unawaited(clearPrescriptionDraft());
        return null;
      }
      final ageMs = DateTime.now().millisecondsSinceEpoch - savedAtMs;
      if (ageMs < 0 || ageMs > _prescriptionDraftTtl.inMilliseconds) {
        unawaited(clearPrescriptionDraft());
        return null;
      }
      return url;
    } catch (_) {
      unawaited(clearPrescriptionDraft());
      return null;
    }
  }

  Future<void> clearPrescriptionDraft() async {
    await _prefs.remove(_prescriptionDraftKey);
  }

  static String _catalogKey(String category, [int? storeId]) =>
      storeId != null ? '$_productCatalogPrefix${category}_$storeId' : '$_productCatalogPrefix$category';

  String? getProductCatalogJson(String category, [int? storeId]) =>
      _prefs.getString(_catalogKey(category, storeId));

  Future<void> saveProductCatalogJson(String category, String json, [int? storeId]) async {
    final key = _catalogKey(category, storeId);
    await _prefs.setString(key, json);

    // Maintain a bounded LRU index so SharedPreferences does not grow without
    // limit as users browse many stores over time.
    final lru = List<String>.from(
      _prefs.getStringList(_productCatalogLruKey) ?? const [],
    );
    lru.remove(key);
    lru.insert(0, key);

    // Pick up any legacy keys written before LRU tracking existed so they are
    // also bounded under maxCachedCatalogs.
    final allCatalogKeys = _prefs
        .getKeys()
        .where((k) => k.startsWith(_productCatalogPrefix))
        .toSet();
    lru.removeWhere((k) => !allCatalogKeys.contains(k));
    for (final k in allCatalogKeys) {
      if (!lru.contains(k)) lru.add(k);
    }

    final evictions = <Future<bool>>[];
    if (lru.length > maxCachedCatalogs) {
      final overflow = lru.sublist(maxCachedCatalogs);
      lru.removeRange(maxCachedCatalogs, lru.length);
      for (final oldKey in overflow) {
        evictions.add(_prefs.remove(oldKey));
      }
    }
    evictions.add(_prefs.setStringList(_productCatalogLruKey, lru));
    await Future.wait(evictions);
  }

  Future<void> clearProductCatalog(String category, [int? storeId]) async {
    final key = _catalogKey(category, storeId);
    final lru = List<String>.from(
      _prefs.getStringList(_productCatalogLruKey) ?? const [],
    )..remove(key);
    await Future.wait([
      _prefs.remove(key),
      _prefs.setStringList(_productCatalogLruKey, lru),
    ]);
  }

  String? getClientPricingJson() => _prefs.getString(_clientPricingCacheKey);

  Future<void> saveClientPricingJson(String json) async {
    await _prefs.setString(_clientPricingCacheKey, json);
  }

  Future<void> clearClientPricingCache() async {
    await _prefs.remove(_clientPricingCacheKey);
  }

  String? getHomeOffersJson() => _prefs.getString(_homeOffersCacheKey);

  Future<void> saveHomeOffersJson(String json) async {
    await _prefs.setString(_homeOffersCacheKey, json);
  }

  Future<void> clearHomeOffersCache() async {
    await _prefs.remove(_homeOffersCacheKey);
  }

  String? getShopStoresJson() => _prefs.getString(_shopStoresCacheKey);

  Future<void> saveShopStoresJson(String json) async {
    await _prefs.setString(_shopStoresCacheKey, json);
  }

  Future<void> clearShopStoresCache() async {
    await _prefs.remove(_shopStoresCacheKey);
  }

  /// Persists the shop cart's recipient form fields (name/phone/address/notes)
  /// so they survive navigating away from the cart screen or an app restart.
  Future<void> saveCartRecipientInfo({
    required String name,
    required String phone,
    required String address,
    required String notes,
  }) async {
    await Future.wait([
      _prefs.setString(_cartRecipientNameKey, name),
      _prefs.setString(_cartRecipientPhoneKey, phone),
      _prefs.setString(_cartRecipientAddressKey, address),
      _prefs.setString(_cartRecipientNotesKey, notes),
      _prefs.setBool(_cartRecipientFallbackKey, true),
    ]);
  }

  bool get _hasCartRecipientFallback =>
      _prefs.getBool(_cartRecipientFallbackKey) ?? false;
  String? getCartRecipientName() => _hasCartRecipientFallback
      ? _prefs.getString(_cartRecipientNameKey)
      : null;
  String? getCartRecipientPhone() => _hasCartRecipientFallback
      ? _prefs.getString(_cartRecipientPhoneKey)
      : null;
  String? getCartRecipientAddress() => _hasCartRecipientFallback
      ? _prefs.getString(_cartRecipientAddressKey)
      : null;
  String? getCartRecipientNotes() => _prefs.getString(_cartRecipientNotesKey);

  Future<void> saveCartNotes(String notes) async {
    await _prefs.setString(_cartRecipientNotesKey, notes);
  }

  String? getCartNotes() => _prefs.getString(_cartRecipientNotesKey);

  Future<void> clearCartRecipientInfo() async {
    await Future.wait([
      _prefs.remove(_cartRecipientNameKey),
      _prefs.remove(_cartRecipientPhoneKey),
      _prefs.remove(_cartRecipientAddressKey),
      _prefs.remove(_cartRecipientNotesKey),
      _prefs.remove(_cartRecipientFallbackKey),
    ]);
  }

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
  /// logout, and [clearSession] so closing the app does not hide the wait).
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

  /// Clear user login session data while preserving onboarding completion.
  Future<bool> clearSession() async {
    _sessionGeneration++;
    _profileSyncedThisSession = false;
    sessionInvalidation.notifyListeners();
    final recipientsKey = _shippingRecipientsKey;
    final prescriptionDraftKey = _prescriptionDraftKey;
    final offlineCacheKeys = _prefs
        .getKeys()
        .where(
          (key) =>
              key.startsWith(_offlineCachePrefix) ||
              key.startsWith('captain_collected_shops_'),
        )
        .toList();
    final results = await Future.wait([
      _prefs.remove(_userRoleKey),
      _prefs.remove(_cartKey),
      _prefs.remove(_ordersHistoryDetailKey),
      _prefs.remove(_clientPricingCacheKey),
      _prefs.remove(_cartRecipientNameKey),
      _prefs.remove(_cartRecipientPhoneKey),
      _prefs.remove(_cartRecipientAddressKey),
      _prefs.remove(_cartRecipientNotesKey),
      _prefs.remove(_cartRecipientFallbackKey),
      _prefs.remove(recipientsKey),
      _prefs.remove(prescriptionDraftKey),
      _prefs.remove(_addressKey),
      _prefs.remove(_serviceAreaIdKey),
      _prefs.remove(_serviceAreaNameKey),
      _prefs.remove(_suggestedAreaNameKey),
      _prefs.remove(_availableRolesKey),
      _prefs.remove(_primaryRoleKey),
      _prefs.remove(_storeSummaryKey),
      _prefs.remove(_userIdKey),
      _prefs.remove(_fullNameKey),
      _prefs.remove(_phoneNumberKey),
      ...offlineCacheKeys.map(_prefs.remove),
    ]);
    notifyListeners();
    return results.every((removed) => removed);
  }

  @override
  void dispose() {
    sessionInvalidation.dispose();
    super.dispose();
  }
}

/// Safely attaches [listener] to [storage]'s `sessionInvalidation` notifier,
/// tolerating unstubbed Mocktail mocks in isolated tests.
void addSessionInvalidationListener(
  StorageService? storage,
  VoidCallback listener,
) {
  if (storage == null) return;
  try {
    storage.sessionInvalidation.addListener(listener);
  } catch (_) {
    // Unstubbed mock in test environment.
  }
}

/// Safely detaches [listener] from [storage]'s `sessionInvalidation` notifier.
void removeSessionInvalidationListener(
  StorageService? storage,
  VoidCallback listener,
) {
  if (storage == null) return;
  try {
    storage.sessionInvalidation.removeListener(listener);
  } catch (_) {
    // Unstubbed mock in test environment.
  }
}
