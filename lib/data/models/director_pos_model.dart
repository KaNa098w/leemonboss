import '../../domain/entities/director_pos.dart';

class DirectorPosModel extends DirectorPos {
  const DirectorPosModel({
    required super.id,
    required super.name,
    required super.accountId,
    required super.storeId,
    required super.organizationId,
  });

  factory DirectorPosModel.fromJson(Map<String, dynamic> json) {
    return DirectorPosModel(
      id: json['id'].toString(),
      name: (json['name'] ?? '') as String,
      accountId: (json['account_id'] ?? '').toString(),
      storeId: (json['store_id'] ?? '').toString(),
      organizationId: (json['organization_id'] ?? '').toString(),
    );
  }
}
