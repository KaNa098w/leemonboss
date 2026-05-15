import '../../domain/entities/director_organization.dart';
import 'director_store_model.dart';

class DirectorOrganizationModel extends DirectorOrganization {
  const DirectorOrganizationModel({
    required super.id,
    required super.name,
    required super.isActive,
    super.stores = const [],
  });

  factory DirectorOrganizationModel.fromJson(Map<String, dynamic> json) {
    final rawStores = (json['stores'] as List<dynamic>?) ?? const [];
    return DirectorOrganizationModel(
      id: json['id'].toString(),
      name: (json['name'] ?? '') as String,
      isActive: json['is_active'] == true,
      stores: rawStores
          .map((store) => DirectorStoreModel.fromJson(store as Map<String, dynamic>))
          .toList(),
    );
  }
}
