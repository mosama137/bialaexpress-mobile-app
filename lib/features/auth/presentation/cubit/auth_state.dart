import 'package:equatable/equatable.dart';
import '../../domain/entities/auth_user.dart';

sealed class AuthState extends Equatable {
  const AuthState();
}

final class AuthInitial extends AuthState {
  const AuthInitial();
  @override
  List<Object?> get props => [];
}

final class AuthLoading extends AuthState {
  const AuthLoading();
  @override
  List<Object?> get props => [];
}

final class AuthenticatedAsCustomer extends AuthState {
  final AuthUser user;
  const AuthenticatedAsCustomer(this.user);
  @override
  List<Object?> get props => [user];
}

final class AuthenticatedAsDriver extends AuthState {
  final AuthUser user;
  const AuthenticatedAsDriver(this.user);
  @override
  List<Object?> get props => [user];
}

final class AuthenticatedAsStore extends AuthState {
  final AuthUser user;
  const AuthenticatedAsStore(this.user);
  @override
  List<Object?> get props => [user];
}

final class RoleSelectionRequired extends AuthState {
  final AuthUser user;
  const RoleSelectionRequired(this.user);
  @override
  List<Object?> get props => [user];
}

final class AuthError extends AuthState {
  final String message;
  const AuthError(this.message);
  @override
  List<Object?> get props => [message];
}

final class CompleteProfileRequired extends AuthState {
  const CompleteProfileRequired();
  @override
  List<Object?> get props => [];
}

final class OtpSending extends AuthState {
  const OtpSending();
  @override
  List<Object?> get props => [];
}

final class OtpSent extends AuthState {
  const OtpSent();
  @override
  List<Object?> get props => [];
}

final class OtpSendError extends AuthState {
  final String message;
  const OtpSendError(this.message);
  @override
  List<Object?> get props => [message];
}

final class OtpVerifying extends AuthState {
  const OtpVerifying();
  @override
  List<Object?> get props => [];
}

final class OtpVerifyError extends AuthState {
  final String message;
  final String? code;
  final int? retryAfterSeconds;
  const OtpVerifyError(this.message, {this.code, this.retryAfterSeconds});
  @override
  List<Object?> get props => [message, code, retryAfterSeconds];
}
