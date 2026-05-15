import '../entities/director_organization.dart';
import '../repositories/director_repository.dart';

class GetDirectorFiltersUseCase {
  const GetDirectorFiltersUseCase(this._repository);

  final DirectorRepository _repository;

  Future<List<DirectorOrganization>> call() => _repository.getFilters();
}
