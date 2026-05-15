import '../entities/director_dashboard.dart';
import '../entities/director_organization.dart';
import '../entities/dashboard_query.dart';

abstract class DirectorRepository {
  Future<List<DirectorOrganization>> getFilters();

  Future<DirectorDashboard> getDashboard(DashboardQuery query);
}
