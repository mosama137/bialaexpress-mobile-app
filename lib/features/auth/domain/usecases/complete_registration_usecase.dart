import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../entities/auth_user.dart';
import '../repositories/auth_repository.dart';

@injectable
class CompleteRegistrationUseCase {
  final AuthRepository _repository;
  CompleteRegistrationUseCase(this._repository);
  Future<Result<AuthUser>> call(
    String token,
    String name,
    String address, {
    String? serviceAreaId,
    String? suggestedAreaName,
  }) => _repository.completeRegistration(
    token,
    name,
    address,
    serviceAreaId: serviceAreaId,
    suggestedAreaName: suggestedAreaName,
  );
}
