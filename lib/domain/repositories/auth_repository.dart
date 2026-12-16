import '../entities/director_user.dart';

abstract class AuthRepository {
  Future<DirectorUser> login({
    required String login,
    required String password,
    required String deviceName,
  });

  Future<DirectorUser> getCurrentUser();

  Future<String?> getSavedToken();

  Future<void> saveToken(String token);

  Future<void> clearToken();

  Future<void> deleteAccount();
}
