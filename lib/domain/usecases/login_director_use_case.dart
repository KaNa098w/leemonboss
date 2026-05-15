import '../entities/director_user.dart';
import '../repositories/auth_repository.dart';

class LoginDirectorUseCase {
  const LoginDirectorUseCase(this._repository);

  final AuthRepository _repository;

  Future<DirectorUser> call({
    required String email,
    required String password,
    required String deviceName,
  }) {
    return _repository.login(
      email: email,
      password: password,
      deviceName: deviceName,
    );
  }
}
