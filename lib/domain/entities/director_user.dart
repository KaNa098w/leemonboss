import 'package:equatable/equatable.dart';
import 'director_organization.dart';

class DirectorUser extends Equatable {
  const DirectorUser({
    required this.id,
    required this.name,
    required this.email,
    required this.roles,
    this.organizations = const [],
  });

  final String id;
  final String name;
  final String email;
  final List<String> roles;
  final List<DirectorOrganization> organizations;

  String get initials {
    final parts = name
        .trim()
        .split(RegExp(r'\s+'))
        .where((part) => part.isNotEmpty)
        .take(2);
    return parts
        .map((part) => part.substring(0, 1).toUpperCase())
        .join();
  }

  @override
  List<Object?> get props => [id, name, email, roles, organizations];
}
