import '../../domain/entities/director_store.dart';
import 'director_pos_model.dart';

class DirectorStoreModel extends DirectorStore {
  const DirectorStoreModel({
    required super.id,
    required super.name,
    required super.isActive,
    required super.organizationId,
    super.poses = const [],
  });

  factory DirectorStoreModel.fromJson(Map<String, dynamic> json) {
    final rawPoses = (json['poses'] as List<dynamic>?) ?? const [];
    return DirectorStoreModel(
      id: json['id'].toString(),
      name: (json['name'] ?? '') as String,
      isActive: json['is_active'] == true,
      organizationId: json['organization_id'].toString(),
      poses:
          rawPoses
              .map(
                (pos) => DirectorPosModel.fromJson(pos as Map<String, dynamic>),
              )
              .toList(),
    );
  }
}
