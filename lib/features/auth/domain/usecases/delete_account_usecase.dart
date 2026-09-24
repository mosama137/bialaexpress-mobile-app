import 'package:injectable/injectable.dart';
import '../../../../core/network/result.dart';
import '../repositories/auth_repository.dart';

@injectable
class DeleteAccountUseCase {
  final AuthRepository _repository;
  DeleteAccountUseCase(this._repository);

  Future<Result<void>> call() => _repository.deleteAccount();
}
