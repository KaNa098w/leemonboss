import '../../core/error/app_exception.dart';
import '../../domain/entities/dashboard_query.dart';
import '../../domain/entities/director_dashboard.dart';
import '../../domain/entities/director_organization.dart';
import '../../domain/repositories/director_repository.dart';
import '../datasources/local/auth_local_data_source.dart';
import '../datasources/remote/director_dashboard_remote_data_source.dart';

class DirectorRepositoryImpl implements DirectorRepository {
  DirectorRepositoryImpl({
    required AuthLocalDataSource localDataSource,
    required DirectorDashboardRemoteDataSource remoteDataSource,
  })  : _localDataSource = localDataSource,
        _remoteDataSource = remoteDataSource;

  final AuthLocalDataSource _localDataSource;
  final DirectorDashboardRemoteDataSource _remoteDataSource;

  @override
  Future<DirectorDashboard> getDashboard(DashboardQuery query) async {
    final token = await _requireToken();
    return _remoteDataSource.getDashboard(token: token, query: query);
  }

  @override
  Future<List<DirectorOrganization>> getFilters() async {
    final token = await _requireToken();
    return _remoteDataSource.getFilters(token);
  }

  Future<String> _requireToken() async {
    final token = await _localDataSource.getToken();
    if (token == null || token.isEmpty) {
      throw const AppException(message: 'Сессия истекла. Войдите снова.');
    }
    return token;
  }
}
