import 'dart:async';
import 'package:injectable/injectable.dart';
import '../models/store_summary.dart';
import '../network/api_client.dart';
import '../network/api_endpoints.dart';
import 'storage_service.dart';

/// Refreshes cached identities without allowing an old request to cross sessions.
@lazySingleton
class UserProfileService {
  final ApiClient _api;
  final StorageService _storage;
  int _readRevision = 0;
  Future<void> _pendingWrites = Future<void>.value();
  UserProfileService(this._api, this._storage);

  Future<bool> refresh() async {
    if (_storage.getUserRole() == null || _storage.getUserId() == null) {
      return false;
    }
    try {
      return await _request();
    } catch (_) {
      return false; // Offline profiles continue to use the real cached identity.
    }
  }

  Future<bool> update({
    String? fullName,
    String? address,
    String? serviceAreaId,
    String? suggestedAreaName,
  }) => _request(
    data: {
      if (fullName != null) 'fullName': fullName.trim(),
      if (address != null) 'address': address.trim(),
      if (serviceAreaId != null) 'serviceAreaId': serviceAreaId.trim(),
      if (suggestedAreaName != null)
        'suggestedAreaName': suggestedAreaName.trim(),
    },
  );

  Future<bool> _request({Map<String, dynamic>? data}) async {
    final id = _storage.getUserId();
    final generation = _storage.sessionGeneration;
    final writeDone = data == null ? null : Completer<void>();
    if (writeDone != null) {
      // Invalidate pre-write reads immediately, but never invalidate a write.
      _readRevision++;
      final previousWrites = _pendingWrites;
      _pendingWrites = writeDone.future;
      await previousWrites;
    } else {
      Future<void> writes;
      do {
        writes = _pendingWrites;
        await writes;
      } while (!identical(writes, _pendingWrites));
    }
    final readRevision = data == null ? ++_readRevision : null;
    try {
      if (id == null ||
          !_storage.isCurrentSession(generation) ||
          id != _storage.getUserId()) {
        return false;
      }
      final response = data == null
          ? await _api.dio.get(ApiEndpoints.updateProfile)
          : await _api.dio.post(ApiEndpoints.updateProfile, data: data);
      if (!_storage.isCurrentSession(generation) ||
          id != _storage.getUserId() ||
          (readRevision != null && readRevision != _readRevision)) {
        return false;
      }
      final body = response.data;
      final user = body is Map ? body['data'] : null;
      if (user is! Map<String, dynamic>) return false;
      if (user['userId'] != null && user['userId'] != id) return false;
      final fullName = user['fullName'] as String? ?? _storage.getFullName();
      final phoneNumber =
          user['phoneNumber'] as String? ?? _storage.getPhoneNumber();
      if (fullName == null || phoneNumber == null) return false;
      await _storage.saveUserProfile(
        userId: id,
        fullName: fullName,
        phoneNumber: phoneNumber,
        address: user.containsKey('address')
            ? user['address'] as String?
            : _storage.getAddress(),
        updateServiceArea: user.containsKey('serviceAreaId'),
        serviceAreaId: user['serviceAreaId']?.toString(),
        serviceAreaName: user['serviceAreaName']?.toString(),
        suggestedAreaName: user['suggestedAreaName']?.toString(),
        markSynced: true,
      );
      final rawRoles = user['availableRoles'];
      final availableRoles = rawRoles is List
          ? rawRoles.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
          : null;
      final primaryRole = user['primaryRole']?.toString();
      final rawStore = user['store'];
      final storeSummary = rawStore is Map<String, dynamic>
          ? StoreSummary.fromJson(rawStore)
          : null;
      if (availableRoles != null || primaryRole != null || user.containsKey('store')) {
        await _storage.saveRoleMetadata(
          availableRoles: availableRoles,
          primaryRole: primaryRole,
          store: storeSummary,
          updateStore: user.containsKey('store'),
        );
      }
      return _storage.isCurrentSession(generation) &&
          id == _storage.getUserId();
    } finally {
      writeDone?.complete();
    }
  }
}
