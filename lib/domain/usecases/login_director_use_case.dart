import '../entities/director_user.dart';
import '../repositories/auth_repository.dart';

class LoginDirectorUseCase {
  const LoginDirectorUseCase(this._repository);

  final AuthRepository _repository;

  Future<DirectorUser> call({
    required String login,
    required String password,
    required String deviceName,
  }) {
    return _repository.login(
      login: login,
      password: password,
      deviceName: deviceName,
    );
  }
}
