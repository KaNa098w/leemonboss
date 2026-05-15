import '../entities/dashboard_query.dart';
import '../entities/director_dashboard.dart';
import '../repositories/director_repository.dart';

class GetDirectorDashboardUseCase {
  const GetDirectorDashboardUseCase(this._repository);

  final DirectorRepository _repository;

  Future<DirectorDashboard> call(DashboardQuery query) {
    return _repository.getDashboard(query);
  }
}
