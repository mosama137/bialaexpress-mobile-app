import 'package:equatable/equatable.dart';
import '../../../../core/models/store_summary.dart';

class AuthUser extends Equatable {
  final int userId;
  final String token;
  final String refreshToken;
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

  const AuthUser({
    required this.userId,
    required this.token,
    required this.refreshToken,
    required this.fullName,
    required this.phoneNumber,
    this.address,
    this.serviceAreaId,
    this.serviceAreaName,
    this.suggestedAreaName,
    required this.role,
    String? primaryRole,
    List<String>? availableRoles,
    this.store,
    required this.fcmToken,
    required this.isActive,
    required this.isVerified,
  }) : primaryRole = primaryRole ?? role,
       availableRoles = availableRoles ?? const ['USER'];

  @override
  List<Object?> get props => [
    userId,
    token,
    refreshToken,
    fullName,
    phoneNumber,
    address,
    serviceAreaId,
    serviceAreaName,
    suggestedAreaName,
    role,
    primaryRole,
    availableRoles,
    store,
    fcmToken,
    isActive,
    isVerified,
  ];
}
