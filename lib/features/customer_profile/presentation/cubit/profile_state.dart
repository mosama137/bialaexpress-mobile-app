import 'package:equatable/equatable.dart';

class UserProfile extends Equatable {
  final String name;
  final String phone;
  final String? address;
  final String? serviceAreaId;
  final String? serviceAreaName;
  final String? suggestedAreaName;

  const UserProfile({
    required this.name,
    required this.phone,
    this.address,
    this.serviceAreaId,
    this.serviceAreaName,
    this.suggestedAreaName,
  });

  String get displayAreaLabel {
    if (serviceAreaId == null || serviceAreaId!.isEmpty) return 'تحديد المنطقة';
    if (serviceAreaId == 'OTHER') {
      final s = suggestedAreaName?.trim();
      return s != null && s.isNotEmpty ? 'أخرى ($s)' : 'أخرى';
    }
    return serviceAreaName ?? serviceAreaId!;
  }

  @override
  List<Object?> get props => [
    name,
    phone,
    address,
    serviceAreaId,
    serviceAreaName,
    suggestedAreaName,
  ];
}

abstract class ProfileState extends Equatable {
  const ProfileState();

  @override
  List<Object?> get props => [];
}

class ProfileInitial extends ProfileState {}

class ProfileLoading extends ProfileState {}

class ProfileLoaded extends ProfileState {
  final UserProfile profile;

  const ProfileLoaded({required this.profile});

  @override
  List<Object?> get props => [profile];
}

class ProfileError extends ProfileState {
  final String message;

  const ProfileError(this.message);

  @override
  List<Object?> get props => [message];
}

class ProfileNameUpdateError extends ProfileState {
  final String message;
  final UserProfile profile;

  const ProfileNameUpdateError(this.message, this.profile);

  @override
  List<Object?> get props => [message, profile];
}
