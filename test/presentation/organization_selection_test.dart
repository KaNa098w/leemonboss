import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:leemon_boss/core/error/app_exception.dart';
import 'package:leemon_boss/data/datasources/local/organization_selection_local_data_source.dart';
import 'package:leemon_boss/domain/entities/dashboard_query.dart';
import 'package:leemon_boss/domain/entities/director_dashboard.dart';
import 'package:leemon_boss/domain/entities/director_organization.dart';
import 'package:leemon_boss/domain/repositories/director_repository.dart';
import 'package:leemon_boss/domain/usecases/get_director_dashboard_use_case.dart';
import 'package:leemon_boss/domain/usecases/get_director_filters_use_case.dart';
import 'package:leemon_boss/presentation/dashboard/cubit/dashboard_cubit.dart';

const first = DirectorOrganization(id: '1', name: 'First', isActive: true);
const second = DirectorOrganization(id: '2', name: 'Second', isActive: true);

class _Repository implements DirectorRepository {
  List<DirectorOrganization> organizations = [first, second];
  final requestedIds = <String>[];

  @override
  Future<List<DirectorOrganization>> getFilters() async => organizations;

  @override
  Future<DirectorDashboard> getDashboard(DashboardQuery query) async {
    requestedIds.add(query.organizationId);
    throw const AppException(message: 'Offline');
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('Restores choice after a new session and isolates accounts', () async {
    FlutterSecureStorage.setMockInitialValues({});
    final repository = _Repository();
    DashboardCubit create(String scope) => DashboardCubit(
      organizationSelection: OrganizationSelectionLocalDataSource(
        const FlutterSecureStorage(),
        scope: scope,
      ),
      getDirectorFiltersUseCase: GetDirectorFiltersUseCase(repository),
      getDirectorDashboardUseCase: GetDirectorDashboardUseCase(repository),
    );

    final original = create('production:user1');
    await original.load();
    await original.selectOrganization(second);
    await original.close();

    final restored = create('production:user1');
    await restored.load();
    expect(restored.state.selectedOrganization, second);
    expect(repository.requestedIds.last, second.id);
    await restored.close();

    for (final scope in ['production:user2', 'stage:user1']) {
      final other = create(scope);
      await other.load();
      expect(other.state.selectedOrganization, first);
      await other.close();
    }

    repository.organizations = [first];
    final removed = create('production:user1');
    await removed.load();
    expect(removed.state.selectedOrganization, first);
    expect(repository.requestedIds.last, first.id);
    await removed.close();
  });
}
