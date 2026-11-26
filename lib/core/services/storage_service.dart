import 'dart:convert';
import 'dart:math';

import 'package:injectable/injectable.dart';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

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
  static const String _shippingRecipientsPrefix = 'shipping_recipients_v1_';
  static const int _shippingRecipientsLimit = 8;
  static const String _customerServicePhoneKey = 'customer_service_phone';
  static const String _deviceIdKey = 'device_install_id';
  static const String _dailyCoverageDateKey = 'daily_coverage_check_date';
  static const String _dailyCoverageLocationKey =
      'daily_coverage_check_location';
  static final _deviceIdPattern = RegExp(
    r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$',
  );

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

  /// Persist the logged-in user's profile fields for use after app restart.
  Future<void> saveUserProfile({
    required int userId,
    required String fullName,
    required String phoneNumber,
    String? address,
  }) async {
    if (_isLoggingOut) return;
    if (getUserId() != userId) {
      _sessionGeneration++;
      sessionInvalidation.notifyListeners();
      final generation = _sessionGeneration;
      await clearCartRecipientInfo();
      if (!isCurrentSession(generation)) return;
    }
    final generation = _sessionGeneration;
    await _prefs.setInt(_userIdKey, userId);
    if (!isCurrentSession(generation)) return;
    await _prefs.setString(_fullNameKey, fullName);
    if (!isCurrentSession(generation)) return;
    await _prefs.setString(_phoneNumberKey, phoneNumber);
    if (!isCurrentSession(generation)) return;
    if (address == null) {
      await _prefs.remove(_addressKey);
    } else {
      await _prefs.setString(_addressKey, address);
    }
  }

  int? getUserId() => _prefs.getInt(_userIdKey);
  String? getFullName() => _prefs.getString(_fullNameKey);
  String? getPhoneNumber() => _prefs.getString(_phoneNumberKey);
  String? getAddress() => _prefs.getString(_addressKey);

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

  static String _catalogKey(String category, [int? storeId]) =>
      storeId != null ? '$_productCatalogPrefix${category}_$storeId' : '$_productCatalogPrefix$category';

  String? getProductCatalogJson(String category, [int? storeId]) =>
      _prefs.getString(_catalogKey(category, storeId));

  Future<void> saveProductCatalogJson(String category, String json, [int? storeId]) async {
    await _prefs.setString(_catalogKey(category, storeId), json);
  }

  Future<void> clearProductCatalog(String category, [int? storeId]) async {
    await _prefs.remove(_catalogKey(category, storeId));
  }

  /// Persists the shop cart's recipient form fields (name/phone/address/notes)
  /// so they survive navigating away from the cart screen or an app restart.
  Future<void> saveCartRecipientInfo({
    required String name,
    required String phone,
    required String address,
    required String notes,
  }) async {
    await _prefs.setString(_cartRecipientNameKey, name);
    await _prefs.setString(_cartRecipientPhoneKey, phone);
    await _prefs.setString(_cartRecipientAddressKey, address);
    await _prefs.setString(_cartRecipientNotesKey, notes);
    await _prefs.setBool(_cartRecipientFallbackKey, true);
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

  static String _todayDateString([DateTime? now]) {
    final d = now ?? DateTime.now();
    return '${d.year.toString().padLeft(4, '0')}-'
        '${d.month.toString().padLeft(2, '0')}-'
        '${d.day.toString().padLeft(2, '0')}';
  }

  /// Whether the customer has already completed a successful coverage check today.
  bool hasCompletedDailyCoverageToday([DateTime? now]) {
    return _prefs.getString(_dailyCoverageDateKey) == _todayDateString(now);
  }

  /// Returns today's verified location map if the daily check succeeded today.
  Map<String, dynamic>? getDailyCoverageLocation([DateTime? now]) {
    if (!hasCompletedDailyCoverageToday(now)) return null;
    final raw = _prefs.getString(_dailyCoverageLocationKey);
    if (raw == null || raw.isEmpty) return null;
    try {
      final decoded = jsonDecode(raw);
      return decoded is Map<String, dynamic> ? decoded : null;
    } catch (_) {
      return null;
    }
  }

  /// Persists today's successful coverage verification and optional coordinates.
  Future<void> saveDailyCoverageSuccess({
    Map<String, dynamic>? location,
    DateTime? now,
  }) async {
    await _prefs.setString(_dailyCoverageDateKey, _todayDateString(now));
    if (location != null) {
      await _prefs.setString(_dailyCoverageLocationKey, jsonEncode(location));
    } else {
      await _prefs.remove(_dailyCoverageLocationKey);
    }
  }

  /// Clears stored daily coverage verification (e.g. on logout).
  Future<void> clearDailyCoverage() async {
    await Future.wait([
      _prefs.remove(_dailyCoverageDateKey),
      _prefs.remove(_dailyCoverageLocationKey),
    ]);
  }

  /// Stable opaque install ID for the server-side OTP resend cooldown. It is
  /// generated once, survives app restarts, and is intentionally preserved by
  /// [clearSession] and logout — rotating it (reinstall/clear-data) starts a
  /// fresh cooldown. Stored values that fail validation are replaced.
  Future<String> getDeviceId() async {
    final stored = _prefs.getString(_deviceIdKey);
    if (stored != null && _deviceIdPattern.hasMatch(stored)) return stored;
    final id = _newUuidV4();
    await _prefs.setString(_deviceIdKey, id);
    return id;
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
    sessionInvalidation.notifyListeners();
    final recipientsKey = _shippingRecipientsKey;
    final results = await Future.wait([
      _prefs.remove(_userRoleKey),
      _prefs.remove(_cartRecipientNameKey),
      _prefs.remove(_cartRecipientPhoneKey),
      _prefs.remove(_cartRecipientAddressKey),
      _prefs.remove(_cartRecipientNotesKey),
      _prefs.remove(_cartRecipientFallbackKey),
      _prefs.remove(recipientsKey),
      _prefs.remove(_addressKey),
      _prefs.remove(_userIdKey),
      _prefs.remove(_fullNameKey),
      _prefs.remove(_phoneNumberKey),
      _prefs.remove(_dailyCoverageDateKey),
      _prefs.remove(_dailyCoverageLocationKey),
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
