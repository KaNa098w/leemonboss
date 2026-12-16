import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import '../config/app_config.dart';
import 'api_client.dart';

enum ApiEnvironment {
  production('production', 'Production', 'https://leemon.kz'),
  stage('stage', 'Stage', 'https://stage.leemon.kz');

  const ApiEnvironment(this.key, this.label, this.baseUrl);

  final String key;
  final String label;
  final String baseUrl;
}

class ApiEnvironmentService {
  ApiEnvironmentService(this._storage, this._apiClient);

  static const _environmentKey = 'director_api_environment';

  final FlutterSecureStorage _storage;
  final ApiClient _apiClient;

  ApiEnvironment _current = _environmentFromBaseUrl(AppConfig.baseUrl);

  ApiEnvironment get current => _current;
  String get baseUrl => _apiClient.dio.options.baseUrl;

  Future<void> load() async {
    final savedKey = await _storage.read(key: _environmentKey);
    _apply(_environmentFromKey(savedKey) ?? ApiEnvironment.production);
  }

  Future<void> setEnvironment(ApiEnvironment environment) async {
    await _storage.write(key: _environmentKey, value: environment.key);
    _apply(environment);
  }

  void _apply(ApiEnvironment environment) {
    _current = environment;
    _apiClient.dio.options.baseUrl = environment.baseUrl;
  }

  static ApiEnvironment _environmentFromBaseUrl(String value) {
    final normalized = value.toLowerCase();
    if (normalized.contains('stage.leemon.kz')) {
      return ApiEnvironment.stage;
    }
    return ApiEnvironment.production;
  }

  static ApiEnvironment? _environmentFromKey(String? value) {
    if (value == null || value.trim().isEmpty) {
      return null;
    }
    for (final environment in ApiEnvironment.values) {
      if (environment.key == value) {
        return environment;
      }
    }
    return null;
  }
}
