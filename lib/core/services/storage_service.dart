import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:injectable/injectable.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../models/store_summary.dart';

part 'storage_cart_part.dart';
part 'storage_catalog_part.dart';
part 'storage_device_part.dart';

@lazySingleton
class StorageService extends ChangeNotifier
    with _StorageCartMixin, _StorageCatalogCacheMixin, _StorageDeviceMixin {
  @override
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
  static const int maxCachedCatalogs = 15;
  static const String _ordersHistoryDetailKey = 'orders_history_detail';
  static const String _offlineCachePrefix = 'offline_cache_';

  bool _profileSyncedThisSession = false;
  bool get profileSyncedThisSession => _profileSyncedThisSession;
  int _sessionGeneration = 0;
  // Invalidates native work immediately, before asynchronous profile writes
  // finish and the role is ready to trigger checks for the next session.
  final sessionInvalidation = ChangeNotifier();
  int get sessionGeneration => _sessionGeneration;
  bool _isLoggingOut = false;
  bool get isLoggingOut => _isLoggingOut;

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

  /// Get the stored user role ('customer', 'driver', or 'store') if logged in.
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
      _prefs.remove(_StorageCartMixin._cartKey),
      _prefs.remove(_ordersHistoryDetailKey),
      _prefs.remove(_StorageCatalogCacheMixin._clientPricingCacheKey),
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
        writes.add(
          _prefs.remove(_StorageCatalogCacheMixin._clientPricingCacheKey),
        );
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

  @override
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
    if (stored != null && stored.isNotEmpty) {
      return List<String>.unmodifiable(stored);
    }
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
        writes.add(
          _prefs.setString(_storeSummaryKey, jsonEncode(store.toJson())),
        );
      }
    }
    if (writes.isNotEmpty) {
      await Future.wait(writes);
      notifyListeners();
    }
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
      _prefs.remove(_StorageCartMixin._cartKey),
      _prefs.remove(_ordersHistoryDetailKey),
      _prefs.remove(_StorageCatalogCacheMixin._clientPricingCacheKey),
      _prefs.remove(_StorageCartMixin._cartRecipientNameKey),
      _prefs.remove(_StorageCartMixin._cartRecipientPhoneKey),
      _prefs.remove(_StorageCartMixin._cartRecipientAddressKey),
      _prefs.remove(_StorageCartMixin._cartRecipientNotesKey),
      _prefs.remove(_StorageCartMixin._cartRecipientFallbackKey),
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
