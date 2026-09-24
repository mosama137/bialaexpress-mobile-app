import 'package:equatable/equatable.dart';

class AuthUser extends Equatable {
  final int userId;
  final String token;
  final String refreshToken;
  final String fullName;
  final String phoneNumber;
  final String? address;
  final String role;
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
    required this.role,
    required this.fcmToken,
    required this.isActive,
    required this.isVerified,
  });

  @override
  List<Object?> get props => [
    userId,
    token,
    refreshToken,
    fullName,
    phoneNumber,
    address,
    role,
    fcmToken,
    isActive,
    isVerified,
  ];
}
