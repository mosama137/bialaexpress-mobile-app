import '../../../../core/models/store_summary.dart';
import '../../domain/entities/auth_user.dart';

class AuthResponseModel {
  final String token;
  final String refreshToken;
  final int userId;
  final String fullName;
  final String phoneNumber;
  final String? address;
  final String? serviceAreaId;
  final String? serviceAreaName;
  final String? suggestedAreaName;
  final String role;
  final String primaryRole;
  final List<String> availableRoles;
  final StoreSummary? store;
  final String fcmToken;
  final bool isActive;
  final bool isVerified;

  const AuthResponseModel({
    required this.token,
    required this.refreshToken,
    required this.userId,
    required this.fullName,
    required this.phoneNumber,
    this.address,
    this.serviceAreaId,
    this.serviceAreaName,
    this.suggestedAreaName,
    required this.role,
    required this.primaryRole,
    required this.availableRoles,
    this.store,
    required this.fcmToken,
    required this.isActive,
    required this.isVerified,
  });

  factory AuthResponseModel.fromJson(Map<String, dynamic> json) {
    final user = json['user'] as Map<String, dynamic>;
    final role = (json['activeRole'] ?? user['role']) as String;
    final primaryRole = (user['primaryRole'] ?? role) as String;
    final rawRoles = json['availableRoles'] ?? user['availableRoles'];
    final availableRoles = rawRoles is List
        ? rawRoles.map((e) => e.toString()).where((e) => e.isNotEmpty).toList()
        : <String>[role];
    final rawStore = json['store'] ?? user['store'];
    final store = rawStore is Map<String, dynamic>
        ? StoreSummary.fromJson(rawStore)
        : null;

    return AuthResponseModel(
      // login response uses lowercase 'accesstoken'/'refreshtoken'; refresh-token endpoint uses camelCase.
      token: (json['accesstoken'] ?? json['accessToken']) as String,
      refreshToken: (json['refreshtoken'] ?? json['refreshToken']) as String,
      userId: user['userId'] as int,
      fullName: user['fullName'] as String,
      phoneNumber: user['phoneNumber'] as String,
      address: user['address'] as String?,
      serviceAreaId: user['serviceAreaId']?.toString(),
      serviceAreaName: user['serviceAreaName']?.toString(),
      suggestedAreaName: user['suggestedAreaName']?.toString(),
      role: role,
      primaryRole: primaryRole,
      availableRoles: availableRoles,
      store: store,
      fcmToken: user['fcmToken'] as String? ?? '',
      isActive: user['isActive'] as bool,
      isVerified: user['isVerified'] as bool,
    );
  }

  AuthUser toEntity() => AuthUser(
    userId: userId,
    token: token,
    refreshToken: refreshToken,
    fullName: fullName,
    phoneNumber: phoneNumber,
    address: address,
    serviceAreaId: serviceAreaId,
    serviceAreaName: serviceAreaName,
    suggestedAreaName: suggestedAreaName,
    role: role,
    primaryRole: primaryRole,
    availableRoles: availableRoles,
    store: store,
    fcmToken: fcmToken,
    isActive: isActive,
    isVerified: isVerified,
  );
}
