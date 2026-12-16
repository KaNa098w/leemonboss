import 'package:dio/dio.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/network/api_client.dart';
import '../../models/director_user_model.dart';

class LoginResponseModel {
  const LoginResponseModel({
    required this.token,
    required this.tokenType,
    required this.user,
  });

  final String token;
  final String tokenType;
  final DirectorUserModel user;
}

class DirectorAuthRemoteDataSource {
  DirectorAuthRemoteDataSource(this._apiClient);

  final ApiClient _apiClient;

  Future<LoginResponseModel> login({
    required String login,
    required String password,
    required String deviceName,
  }) async {
    final trimmedLogin = login.trim();
    final isEmail = trimmedLogin.contains('@');
    try {
      final response = await _apiClient.dio.post<Map<String, dynamic>>(
        '/api/director/login',
        data: {
          if (isEmail) 'email': trimmedLogin else 'phone': trimmedLogin,
          'password': password,
          'device_name': deviceName,
        },
        options: Options(headers: const {'Content-Type': 'application/json'}),
      );

      final data = response.data?['data'] as Map<String, dynamic>? ?? const {};
      return LoginResponseModel(
        token: (data['token'] ?? '') as String,
        tokenType: (data['token_type'] ?? 'Bearer') as String,
        user: DirectorUserModel.fromJson(
          data['user'] as Map<String, dynamic>? ?? const {},
        ),
      );
    } on DioException catch (exception) {
      throw AppException.fromDioException(exception);
    }
  }

  Future<DirectorUserModel> getCurrentUser(String token) async {
    try {
      final response = await _apiClient.dio.get<Map<String, dynamic>>(
        '/api/director/me',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      final data = response.data?['data'] as Map<String, dynamic>? ?? const {};
      return DirectorUserModel.fromJson(data);
    } on DioException catch (exception) {
      throw AppException.fromDioException(exception);
    }
  }
}
