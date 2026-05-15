import 'package:dio/dio.dart';
import '../../../core/error/app_exception.dart';
import '../../../core/network/api_client.dart';
import '../../../domain/entities/dashboard_query.dart';
import '../../models/director_dashboard_model.dart';
import '../../models/director_organization_model.dart';

class DirectorDashboardRemoteDataSource {
  DirectorDashboardRemoteDataSource(this._apiClient);

  final ApiClient _apiClient;

  Future<List<DirectorOrganizationModel>> getFilters(String token) async {
    try {
      final response = await _apiClient.dio.get<Map<String, dynamic>>(
        '/api/director/filters',
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      final data = response.data?['data'] as Map<String, dynamic>? ?? const {};
      final organizations = (data['organizations'] as List<dynamic>?) ?? const [];
      return organizations
          .map(
            (organization) => DirectorOrganizationModel.fromJson(
              organization as Map<String, dynamic>,
            ),
          )
          .toList();
    } on DioException catch (exception) {
      throw AppException.fromDioException(exception);
    }
  }

  Future<DirectorDashboardModel> getDashboard({
    required String token,
    required DashboardQuery query,
  }) async {
    try {
      final response = await _apiClient.dio.get<Map<String, dynamic>>(
        '/api/director/dashboard',
        queryParameters: query.toQueryParameters(),
        options: Options(headers: {'Authorization': 'Bearer $token'}),
      );
      return DirectorDashboardModel.fromJson(response.data ?? const {});
    } on DioException catch (exception) {
      throw AppException.fromDioException(exception);
    }
  }
}
