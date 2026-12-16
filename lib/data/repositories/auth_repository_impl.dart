import '../../domain/entities/director_user.dart';
import '../../domain/repositories/auth_repository.dart';
import '../datasources/local/auth_local_data_source.dart';
import '../datasources/remote/director_auth_remote_data_source.dart';

class AuthRepositoryImpl implements AuthRepository {
  AuthRepositoryImpl({
    required AuthLocalDataSource localDataSource,
    required DirectorAuthRemoteDataSource remoteDataSource,
  }) : _localDataSource = localDataSource,
       _remoteDataSource = remoteDataSource;

  final AuthLocalDataSource _localDataSource;
  final DirectorAuthRemoteDataSource _remoteDataSource;

  @override
  Future<void> clearToken() => _localDataSource.clearToken();

  @override
  Future<DirectorUser> getCurrentUser() async {
    final token = await _localDataSource.getToken();
    if (token == null || token.isEmpty) {
      throw const FormatException('Токен не найден.');
    }

    return _remoteDataSource.getCurrentUser(token);
  }

  @override
  Future<void> deleteAccount() async {
    await _localDataSource.clearToken();
  }

  @override
  Future<String?> getSavedToken() => _localDataSource.getToken();

  @override
  Future<DirectorUser> login({
    required String login,
    required String password,
    required String deviceName,
  }) async {
    final response = await _remoteDataSource.login(
      login: login,
      password: password,
      deviceName: deviceName,
    );
    await _localDataSource.saveToken(response.token);
    return response.user;
  }

  @override
  Future<void> saveToken(String token) => _localDataSource.saveToken(token);
}
