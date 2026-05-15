import 'package:equatable/equatable.dart';
import 'director_pos.dart';

class DirectorStore extends Equatable {
  const DirectorStore({
    required this.id,
    required this.name,
    required this.isActive,
    required this.organizationId,
    this.poses = const [],
  });

  final String id;
  final String name;
  final bool isActive;
  final String organizationId;
  final List<DirectorPos> poses;

  @override
  List<Object?> get props => [id, name, isActive, organizationId, poses];
}
