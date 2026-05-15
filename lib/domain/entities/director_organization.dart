import 'package:equatable/equatable.dart';
import 'director_store.dart';

class DirectorOrganization extends Equatable {
  const DirectorOrganization({
    required this.id,
    required this.name,
    required this.isActive,
    this.stores = const [],
  });

  final String id;
  final String name;
  final bool isActive;
  final List<DirectorStore> stores;

  @override
  List<Object?> get props => [id, name, isActive, stores];
}
