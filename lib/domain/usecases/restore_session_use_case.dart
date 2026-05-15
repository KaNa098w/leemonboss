import '../entities/director_user.dart';
import '../repositories/auth_repository.dart';

class RestoreSessionUseCase {
  const RestoreSessionUseCase(this._repository);

  final AuthRepository _repository;

  Future<DirectorUser?> call() async {
    final token = await _repository.getSavedToken();
    if (token == null || token.isEmpty) {
      return null;
    }

    return _repository.getCurrentUser();
  }
}
