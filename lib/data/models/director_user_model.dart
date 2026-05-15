import '../../domain/entities/director_user.dart';
import 'director_organization_model.dart';

class DirectorUserModel extends DirectorUser {
  const DirectorUserModel({
    required super.id,
    required super.name,
    required super.email,
    required super.roles,
    super.organizations = const [],
  });

  factory DirectorUserModel.fromJson(Map<String, dynamic> json) {
    final rawRoles = (json['roles'] as List<dynamic>?) ?? const [];
    final rawOrganizations = (json['organizations'] as List<dynamic>?) ?? const [];

    return DirectorUserModel(
      id: json['id'].toString(),
      name: (json['name'] ?? '') as String,
      email: (json['email'] ?? '') as String,
      roles: rawRoles.map((role) => role.toString()).toList(),
      organizations: rawOrganizations
          .map(
            (organization) => DirectorOrganizationModel.fromJson(
              organization as Map<String, dynamic>,
            ),
          )
          .toList(),
    );
  }
}
